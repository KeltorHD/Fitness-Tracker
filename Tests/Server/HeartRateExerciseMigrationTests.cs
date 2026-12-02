using FitLife.Backend;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Xunit;

namespace FitLife.Server.Tests;

/// <summary>Проверяет миграцию прежних измерений пульса на отдельной PostgreSQL.</summary>
[Trait("Category", "PostgreSQL")]
public sealed class HeartRateExerciseMigrationTests
{
    /// <summary>Обновление и повторное применение nullable-колонки сохраняют даты и значения старых точек.</summary>
    [Fact]
    public async Task MigrationPreservesExistingUnassignedMeasurementsAsync()
    {
        using var deadline = new CancellationTokenSource(TimeSpan.FromMinutes(2));
        var cancellationToken = deadline.Token;
        await using var fixture = await PostgresDatabase.CreateAsync(cancellationToken);
        var options = new DbContextOptionsBuilder<BackupDbContext>().UseNpgsql(fixture.ConnectionString).Options;
        var owner = Guid.NewGuid().ToString();
        await using (var database = new BackupDbContext(options))
        {
            await database.Database.MigrateAsync(cancellationToken);
            var workout = TrainingTestData.Mutation(TrainingKinds.Workout);
            var heart = TrainingTestData.Edit(TrainingTestData.Mutation(TrainingKinds.HeartRate), value =>
            {
                foreach (var reading in value["readings"]!.AsArray())
                    reading!.AsObject().Remove("workoutExerciseID");
            });
            await new TrainingStorage(database).ApplyBatchAsync(owner, [workout, heart], cancellationToken);
            await database.GetService<IMigrator>().MigrateAsync("20261114145343_AddExerciseLinks", cancellationToken);
        }
        await using var verification = new BackupDbContext(options);
        await verification.Database.MigrateAsync(cancellationToken);
        var readings = await verification.Set<TrainingHeartRateReading>().OrderBy(x => x.Position).ToListAsync(cancellationToken);
        Assert.Equal(2, readings.Count);
        Assert.Equal(93.125, readings[0].BeatsPerMinute);
        Assert.Equal(105.75, readings[1].BeatsPerMinute);
        Assert.All(readings, reading => Assert.Null(reading.WorkoutExerciseID));
        Assert.False(verification.Database.HasPendingModelChanges());
        Assert.Empty(await verification.Database.GetPendingMigrationsAsync(cancellationToken));
    }
}
