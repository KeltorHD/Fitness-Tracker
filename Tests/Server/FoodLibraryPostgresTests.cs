using System.Text.Json;
using FitLife.Backend;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Xunit;

namespace FitLife.Server.Tests;

/// <summary>Миграция сохраняет прежнюю еду, новые агрегаты проходят PostgreSQL и удаляются вместе с аккаунтом.</summary>
[Trait("Category", "PostgreSQL")]
public sealed class FoodLibraryPostgresTests
{
    /// <summary>Обновляет прежнюю схему без потери еды, затем проверяет новые записи и каскад удаления аккаунта.</summary>
    [Fact]
    public async Task UpgradePreservesOldFoodAndRoundTripsNewLibraryAsync()
    {
        using var deadline = new CancellationTokenSource(TimeSpan.FromMinutes(2));
        var cancellationToken = deadline.Token;
        await using var fixture = await PostgresDatabase.CreateAsync(cancellationToken);
        await using var db = new BackupDbContext(new DbContextOptionsBuilder<BackupDbContext>().UseNpgsql(fixture.ConnectionString).Options);
        var previous = db.Database.GetMigrations().TakeWhile(x => !x.EndsWith("AddFoodRecipesAndServingSizes", StringComparison.Ordinal)).Last();
        await db.GetService<IMigrator>().MigrateAsync(previous, cancellationToken);
        var owner = Guid.NewGuid().ToString();
        var storage = new TrainingStorage(db);
        await storage.ApplyAsync(owner, TrainingTestData.Weight(), cancellationToken);
        var oldId = Guid.NewGuid();
        var portionId = Guid.NewGuid();
        db.Add(new TrainingRecordMetadata { OwnerId = owner, Kind = TrainingKinds.FoodEntry, Id = oldId, Revision = 2, Hash = new string('a', 64) });
        db.Add(new NutritionFood { OwnerId = owner, Kind = TrainingKinds.FoodEntry, Id = oldId, Date = 1_700_000_000, Meal = "lunch", Title = "Старая еда", Note = "" });
        var account = await db.TrainingOwners.SingleAsync(x => x.OwnerId == owner, cancellationToken);
        account.Revision = 2;
        await db.SaveChangesAsync(cancellationToken);
        // Записываем прежние колонки без ещё не существующих полей порций.
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "NutritionProduct" ("OwnerId", "Kind", "AggregateId", "Position", "PortionId", "Amount", "ProductId", "Name", "Brand", "Unit", "Calories", "Protein", "Fat", "Carbohydrates")
            VALUES ({owner}, 'foodEntry', {oldId}, 0, {portionId}, 150, 'old-food', 'Старый продукт', '', 'grams', 200, 10, 4, 30)
            """, cancellationToken);

        await db.Database.MigrateAsync(cancellationToken);
        Assert.False(db.Database.HasPendingModelChanges());
        var oldProduct = await db.Set<NutritionProduct>().SingleAsync(x => x.AggregateId == oldId, cancellationToken);
        Assert.Null(oldProduct.ServingsJson);
        Assert.Null(oldProduct.ServingKind);
        Assert.Equal(150, oldProduct.Amount);
        var values = FoodLibrarySyncTests.Mutations();
        var changes = await storage.ApplyBatchAsync(owner, values, cancellationToken);
        foreach (var (expected, actual) in values.Zip(changes))
            Assert.True(JsonElement.DeepEquals(TrainingValidation.Canonical(expected.Kind, expected.Id, expected.Value!.Value), actual.Value!.Value));
        var page = await storage.ChangesAsync(owner, 2, 100,
            new[] { TrainingKinds.SavedFoodProduct, TrainingKinds.FoodRecipe, TrainingKinds.FoodEntry, TrainingKinds.NutritionProfile }, cancellationToken);
        Assert.Equal(values.Count, page.Changes.Count);
        if (Environment.GetEnvironmentVariable("FITLIFE_TEST_FOOD_LIBRARY_PAGE") is { Length: > 0 } path)
            await File.WriteAllBytesAsync(path, JsonSerializer.SerializeToUtf8Bytes(page, TrainingJson.Options), cancellationToken);
        await new BackupStorage(db, TimeProvider.System).DeleteAccount(owner, cancellationToken);
        Assert.Empty(await db.Set<NutritionRecipe>().ToListAsync(cancellationToken));
        Assert.Empty(await db.Set<NutritionProduct>().ToListAsync(cancellationToken));
        Assert.Empty(await db.TrainingRecords.ToListAsync(cancellationToken));
    }
}
