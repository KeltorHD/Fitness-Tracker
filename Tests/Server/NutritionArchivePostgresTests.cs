using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using FitLife.Backend;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitLife.Server.Tests;

/// <summary>Проверяет полный перенос питания из v4 архива в существующие нормализованные таблицы PostgreSQL.</summary>
[Trait("Category", "PostgreSQL")]
public sealed class NutritionArchivePostgresTests
{
    /// <summary>Сохраняет UUID и все поля, не возвращает удалённые записи при рестарте, удаляет архив и питание вместе с аккаунтом.</summary>
    [Fact]
    public async Task ImportPreservesWholeNutritionArchiveAndRunsOnlyOnceAsync()
    {
        using var deadline = new CancellationTokenSource(TimeSpan.FromMinutes(2));
        var cancellationToken = deadline.Token;
        await using var fixture = await PostgresDatabase.CreateAsync(cancellationToken);
        await using var db = new BackupDbContext(new DbContextOptionsBuilder<BackupDbContext>().UseNpgsql(fixture.ConnectionString).Options);
        await db.Database.MigrateAsync(cancellationToken);
        var owner = Guid.NewGuid().ToString();
        var payload = NutritionArchiveTests.Payload();
        var source = AddBackup(db, owner, payload);
        await db.SaveChangesAsync(cancellationToken);
        var storage = new TrainingStorage(db);

        // Act: тот же перенос выполняется при штатном startup после миграций.
        await storage.ImportLatestBackupsAsync(cancellationToken);
        using var document = JsonDocument.Parse(payload);
        var snapshot = TrainingJson.Read<NutritionArchiveData>(document.RootElement.GetProperty("nutrition"));
        var expected = NutritionArchiveValidation.Mutations(snapshot);
        var kinds = expected.Select(x => x.Kind).Distinct().ToArray();
        var page = await storage.ChangesAsync(owner, 0, 100, kinds, cancellationToken);
        Assert.Equal(expected.Count, page.Changes.Count);
        foreach (var value in expected)
        {
            var actual = Assert.Single(page.Changes, x => x.Kind == value.Kind && x.Id == value.Id);
            Assert.True(JsonElement.DeepEquals(value.Value!.Value, actual.Value!.Value));
        }
        Assert.Equal(source.Id, (await db.TrainingOwners.SingleAsync(cancellationToken)).ImportedBackupId);
        Assert.Equal(payload, (await db.Backups.SingleAsync(cancellationToken)).Payload);
        if (Environment.GetEnvironmentVariable("FITLIFE_TEST_NUTRITION_ARCHIVE_PAGE") is { Length: > 0 } path)
            await File.WriteAllBytesAsync(path, JsonSerializer.SerializeToUtf8Bytes(page, TrainingJson.Options), cancellationToken);

        // Assert: повторный startup не восстанавливает удалённое поверх журнала.
        var meal = page.Changes.First(x => x.Kind == TrainingKinds.FoodEntry);
        await storage.ApplyAsync(owner, new TrainingMutation { Kind = meal.Kind, Id = meal.Id, BaseRevision = meal.Revision, Deleted = true }, cancellationToken);
        await storage.ImportLatestBackupsAsync(cancellationToken);
        var next = await storage.ChangesAsync(owner, page.Cursor, 100, kinds, cancellationToken);
        Assert.True(Assert.Single(next.Changes).Deleted);
        await new BackupStorage(db, TimeProvider.System).DeleteAccount(owner, cancellationToken);
        Assert.Empty(await db.Backups.ToListAsync(cancellationToken));
        Assert.Empty(await db.Set<NutritionProduct>().ToListAsync(cancellationToken));
        Assert.Empty(await db.Set<NutritionRecipe>().ToListAsync(cancellationToken));
        Assert.Empty(await db.TrainingRecords.ToListAsync(cancellationToken));
    }

    /// <summary>Невалидный раздел откатывает перенос владельца целиком и сохраняет исходный архив.</summary>
    [Fact]
    public async Task InvalidNutritionRollsBackImportWithoutDeletingOriginalArchiveAsync()
    {
        using var deadline = new CancellationTokenSource(TimeSpan.FromMinutes(2));
        var cancellationToken = deadline.Token;
        await using var fixture = await PostgresDatabase.CreateAsync(cancellationToken);
        await using var db = new BackupDbContext(new DbContextOptionsBuilder<BackupDbContext>().UseNpgsql(fixture.ConnectionString).Options);
        await db.Database.MigrateAsync(cancellationToken);
        var root = JsonNode.Parse(NutritionArchiveTests.Payload())!.AsObject();
        root["bodyWeights"] = new JsonArray(JsonNode.Parse(TrainingTestData.Weight().Value!.Value.GetRawText()));
        root["nutrition"]!["recipes"]![0]!["yieldGrams"] = 0;
        var payload = Encoding.UTF8.GetBytes(root.ToJsonString());
        AddBackup(db, Guid.NewGuid().ToString(), payload);
        await db.SaveChangesAsync(cancellationToken);

        await Assert.ThrowsAsync<InvalidOperationException>(() => new TrainingStorage(db).ImportLatestBackupsAsync(cancellationToken));

        Assert.Equal(payload, (await db.Backups.SingleAsync(cancellationToken)).Payload);
        Assert.Empty(await db.TrainingRecords.ToListAsync(cancellationToken));
        Assert.Empty(await db.Set<NutritionProduct>().ToListAsync(cancellationToken));
        Assert.Empty(await db.TrainingOwners.ToListAsync(cancellationToken));
    }

    /// <summary>Добавляет синтетический архив с согласованным размером и SHA-256 без обхода проверок целостности переноса.</summary>
    private static BackupRecord AddBackup(BackupDbContext db, string owner, byte[] payload)
    {
        var value = new BackupRecord
        {
            Id = Guid.NewGuid(),
            OwnerId = owner,
            Payload = payload,
            Size = payload.Length,
            ArchiveVersion = 4,
            Sha256 = Convert.ToHexStringLower(SHA256.HashData(payload))
        };
        db.Backups.Add(value);
        return value;
    }
}
