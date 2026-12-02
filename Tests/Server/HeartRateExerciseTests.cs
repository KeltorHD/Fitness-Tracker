using System.Net.Http.Json;
using FitLife.Backend;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace FitLife.Server.Tests;

/// <summary>Проверяет сохранение привязок пульса, совместимость старых точек и изоляцию аккаунтов.</summary>
[Trait("Category", "HTTP")]
public sealed class HeartRateExerciseTests
{
    /// <summary>Новая связь проходит HTTP и БД, удаляется офлайн-правкой и недоступна другому аккаунту.</summary>
    [Fact]
    public async Task AssociationSurvivesSyncAndReplacementWithinItsAccountAsync()
    {
        using var factory = new BackendFactory();
        var owner = Guid.NewGuid().ToString();
        using var client = factory.Client(owner);
        using var other = factory.Client(Guid.NewGuid().ToString());
        var workout = TrainingTestData.Mutation(TrainingKinds.Workout);
        var rowId = workout.Value!.Value.GetProperty("exercises")[0].GetProperty("id").GetGuid();
        var heart = TrainingTestData.Edit(TrainingTestData.Mutation(TrainingKinds.HeartRate), value =>
            value["readings"]![0]!["workoutExerciseID"] = rowId);
        await TrainingTestData.SendAsync(client, workout);
        var saved = Assert.Single(await TrainingTestData.SendAsync(client, heart));
        Assert.Equal(rowId, saved.Value!.Value.GetProperty("readings")[0].GetProperty("workoutExerciseID").GetGuid());

        var page = await client.GetFromJsonAsync<TrainingPage>("/v1/training/changes?after=0&limit=100", TrainingJson.Options);
        var restored = Assert.Single(page!.Changes, x => x.Kind == TrainingKinds.HeartRate);
        Assert.Equal(rowId, restored.Value!.Value.GetProperty("readings")[0].GetProperty("workoutExerciseID").GetGuid());
        var otherPage = await other.GetFromJsonAsync<TrainingPage>("/v1/training/changes?after=0&limit=100", TrainingJson.Options);
        Assert.Empty(otherPage!.Changes);
        await using (var scope = factory.Services.CreateAsyncScope())
        {
            var database = scope.ServiceProvider.GetRequiredService<BackupDbContext>();
            var reading = await database.Set<TrainingHeartRateReading>().SingleAsync(x => x.OwnerId == owner && x.Position == 0);
            Assert.Equal(rowId, reading.WorkoutExerciseID);
        }

        var cleared = TrainingTestData.Edit(heart with { BaseRevision = saved.Revision }, value =>
            value["readings"]![0]!.AsObject().Remove("workoutExerciseID"));
        var updated = Assert.Single(await TrainingTestData.SendAsync(client, cleared));
        Assert.False(updated.Value!.Value.GetProperty("readings")[0].TryGetProperty("workoutExerciseID", out _));
        await using (var scope = factory.Services.CreateAsyncScope())
        {
            var database = scope.ServiceProvider.GetRequiredService<BackupDbContext>();
            Assert.All(await database.Set<TrainingHeartRateReading>().Where(x => x.OwnerId == owner).ToListAsync(), x => Assert.Null(x.WorkoutExerciseID));
        }
        await TrainingTestData.SendAsync(client, workout with { BaseRevision = 1, Deleted = true, Value = null });
        await using var finalScope = factory.Services.CreateAsyncScope();
        Assert.Empty(await finalScope.ServiceProvider.GetRequiredService<BackupDbContext>().Set<TrainingHeartRateReading>().Where(x => x.OwnerId == owner).ToListAsync());
    }

    /// <summary>Пустой UUID упражнения не является допустимой привязкой пульса.</summary>
    [Fact]
    public void EmptyExerciseIdentityIsRejected()
    {
        var heart = TrainingTestData.Edit(TrainingTestData.Mutation(TrainingKinds.HeartRate), value =>
            value["readings"]![0]!["workoutExerciseID"] = Guid.Empty);
        Assert.Throws<TrainingException>(() => TrainingValidation.Canonical(heart.Kind, heart.Id, heart.Value!.Value));
    }
}
