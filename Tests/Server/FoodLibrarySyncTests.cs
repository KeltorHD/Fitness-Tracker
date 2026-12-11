using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using FitLife.Backend;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace FitLife.Server.Tests;

/// <summary>Личные продукты и рецепты проходят тот же изолированный CAS-журнал, что и питание.</summary>
[Trait("Category", "HTTP")]
public sealed class FoodLibrarySyncTests
{
    internal const string KINDS = "savedFoodProduct,foodRecipe,foodEntry,nutritionProfile";

    /// <summary>Мутации сформированы настоящим Swift Codable без ручного воспроизведения контракта.</summary>
    internal static List<TrainingMutation> Mutations()
    {
        using var document = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory, "Fixtures", "food-library-contract.json")));
        return document.RootElement.EnumerateArray().Select(entry => new TrainingMutation
        {
            Kind = entry.GetProperty("kind").GetString()!,
            Id = entry.GetProperty("value").GetProperty("id").GetGuid(),
            BaseRevision = 0,
            Deleted = false,
            Value = entry.GetProperty("value").Clone()
        }).ToList();
    }

    /// <summary>Новые поля проходят HTTP, отдельные таблицы, повторную доставку и изоляцию аккаунтов.</summary>
    [Fact]
    public async Task SwiftFoodsRecipesAndServingsRoundTripThroughHttpAsync()
    {
        using var factory = new BackendFactory();
        using var client = factory.Client(Guid.NewGuid().ToString());
        var values = Mutations();
        var saved = await TrainingTestData.SendAsync(client, values.ToArray());
        var repeated = await TrainingTestData.SendAsync(client, values.ToArray());
        Assert.Equal(saved.Select(x => x.Revision), repeated.Select(x => x.Revision));
        const string ALL_KINDS = "workout,template,bodyWeight,heartRate,foodEntry,waterEntry,supplementEntry,supplementPlan,nutritionProfile,exerciseLink,savedFoodProduct,foodRecipe";
        using var response = await client.GetAsync("/v1/training/changes?kinds=" + ALL_KINDS);
        response.EnsureSuccessStatusCode();
        var page = (await response.Content.ReadFromJsonAsync<TrainingPage>(TrainingJson.Options))!;
        Assert.Equal(values.Count, page.Changes.Count);
        foreach (var (expected, actual) in values.Zip(page.Changes))
            Assert.True(JsonElement.DeepEquals(TrainingValidation.Canonical(expected.Kind, expected.Id, expected.Value!.Value), actual.Value!.Value));
        using var other = factory.Client(Guid.NewGuid().ToString());
        using var foreign = await other.GetAsync("/v1/training/changes?kinds=" + KINDS);
        Assert.Empty((await foreign.Content.ReadFromJsonAsync<TrainingPage>(TrainingJson.Options))!.Changes);
        await using var scope = factory.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<BackupDbContext>();
        Assert.Single(await db.Set<NutritionRecipe>().ToListAsync());
        Assert.Equal(4, await db.Set<NutritionProduct>().CountAsync());
    }

    /// <summary>Правка и удаление библиотеки не переписывают КБЖУ уже записанной еды.</summary>
    [Fact]
    public async Task EditingOrDeletingLibraryDoesNotChangeMealSnapshotAsync()
    {
        using var factory = new BackendFactory();
        using var client = factory.Client(Guid.NewGuid().ToString());
        var values = Mutations();
        var saved = await TrainingTestData.SendAsync(client, values.ToArray());
        var edit = TrainingTestData.Edit(values[0] with { BaseRevision = saved[0].Revision }, x => x["product"]!["per100Units"]!["calories"] = 100);
        var updated = Assert.Single(await TrainingTestData.SendAsync(client, edit));
        using var stale = await client.PostAsJsonAsync("/v1/training/changes", new[] { edit }, TrainingJson.Options);
        // Повтор идентичного значения идемпотентен; иное старое изменение вызывает конфликт.
        Assert.Equal(HttpStatusCode.OK, stale.StatusCode);
        using var conflict = await client.PostAsJsonAsync("/v1/training/changes", new[] {
            TrainingTestData.Edit(edit, x => x["product"]!["per100Units"]!["calories"] = 150) }, TrainingJson.Options);
        Assert.Equal(HttpStatusCode.Conflict, conflict.StatusCode);
        await TrainingTestData.SendAsync(client,
            values[0] with { BaseRevision = updated.Revision, Deleted = true, Value = null },
            values[1] with { BaseRevision = saved[1].Revision, Deleted = true, Value = null });
        using var response = await client.GetAsync("/v1/training/changes?kinds=" + KINDS);
        var page = (await response.Content.ReadFromJsonAsync<TrainingPage>(TrainingJson.Options))!;
        var meal = Assert.Single(page.Changes, x => x.Kind == TrainingKinds.FoodEntry);
        Assert.True(JsonElement.DeepEquals(TrainingValidation.Canonical(values[2].Kind, values[2].Id, values[2].Value!.Value), meal.Value!.Value));
        Assert.Equal(2, page.Changes.Count(x => x.Deleted));
    }

    /// <summary>Неполные единицы и неверный выход отклоняются до записи любого агрегата пакета.</summary>
    [Theory]
    [InlineData("weight")]
    [InlineData("yield")]
    [InlineData("count")]
    [InlineData("serving")]
    [InlineData("identity")]
    public async Task InvalidRecipeAndNamedUnitRollBackWholeBatchAsync(string invalid)
    {
        using var factory = new BackendFactory();
        using var client = factory.Client(Guid.NewGuid().ToString());
        var values = Mutations();
        var index = invalid is "yield" or "count" ? 1 : 0;
        values[index] = TrainingTestData.Edit(values[index], x =>
        {
            if (invalid == "yield") x["yieldGrams"] = 0.001;
            if (invalid == "count") x["servingCount"] = 0;
            if (invalid == "weight") x["product"]!["servings"]![0]!["amount"] = 0;
            if (invalid == "serving") x["product"]!["servings"]![0]!["kind"] = "spoon";
            if (invalid == "identity") x["product"]!["id"] = "off:12345678";
        });
        using var response = await client.PostAsJsonAsync("/v1/training/changes", values, TrainingJson.Options);
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        await using var scope = factory.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<BackupDbContext>();
        Assert.Empty(await db.TrainingRecords.ToListAsync());
        Assert.Empty(await db.Set<NutritionProduct>().ToListAsync());
    }
}
