using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using FitLife.Backend;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace FitLife.Server.Tests;

/// <summary>Проверяет транспорт архива с полным питанием через настоящий HTTP и прежний API сохранённых файлов.</summary>
[Trait("Category", "HTTP")]
public sealed class NutritionArchiveTests
{
    /// <summary>Читает воспроизводимый архив, сформированный реальным Swift Core.</summary>
    internal static byte[] Payload() => File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory, "Fixtures", "nutrition-archive.json"));

    /// <summary>Полный раздел питания сохраняется и возвращается без потери фотографий и доступен только владельцу.</summary>
    [Fact]
    public async Task SwiftNutritionArchiveRoundTripsThroughBackupHttpAsync()
    {
        using var factory = new BackendFactory();
        using var client = factory.Client(Guid.NewGuid().ToString());
        using var other = factory.Client(Guid.NewGuid().ToString());
        var id = Guid.NewGuid();
        var payload = Payload();
        Assert.Equal(4, BackupArchiveValidator.Validate(payload));
        using var content = Content(payload);
        using var response = await client.PutAsync($"/v1/backups/{id}", content);
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        Assert.Equal(payload, await client.GetByteArrayAsync($"/v1/backups/{id}"));
        using var foreign = await other.GetAsync($"/v1/backups/{id}");
        Assert.Equal(HttpStatusCode.NotFound, foreign.StatusCode);
    }

    /// <summary>Повреждение любого раздела питания отклоняет весь файл до обращения к хранилищу.</summary>
    [Theory]
    [InlineData("missing")]
    [InlineData("null")]
    [InlineData("duplicate")]
    [InlineData("recipe")]
    [InlineData("photo")]
    [InlineData("profile")]
    public async Task InvalidNutritionArchiveNeverSavesPartialBackupAsync(string invalid)
    {
        var root = JsonNode.Parse(Payload())!.AsObject();
        var nutrition = root["nutrition"]!.AsObject();
        switch (invalid)
        {
            case "missing": nutrition.Remove("products"); break;
            case "null": nutrition["water"] = null; break;
            case "duplicate": nutrition["entries"]!.AsArray().Add(nutrition["entries"]![0]!.DeepClone()); break;
            case "recipe": nutrition["recipes"]![0]!["yieldGrams"] = 0; break;
            case "photo": nutrition["entries"]![0]!["photo"] = Convert.ToBase64String(new byte[] { 1, 2, 3 }); break;
            case "profile": nutrition["profile"]!["goal"]!["calories"] = -1; break;
        }
        var payload = Encoding.UTF8.GetBytes(root.ToJsonString());
        var error = Assert.Throws<BackupException>(() => BackupArchiveValidator.Validate(payload));
        Assert.Equal("invalid_archive", error.Code);
        using var factory = new BackendFactory();
        using var client = factory.Client(Guid.NewGuid().ToString());
        using var content = Content(payload);
        using var response = await client.PutAsync($"/v1/backups/{Guid.NewGuid()}", content);
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        await using var scope = factory.Services.CreateAsyncScope();
        Assert.Empty(await scope.ServiceProvider.GetRequiredService<BackupDbContext>().Backups.ToListAsync());
    }

    /// <summary>Создаёт отдельное тело запроса с прежним MIME-типом FitLife.</summary>
    private static ByteArrayContent Content(byte[] payload)
    {
        var content = new ByteArrayContent(payload);
        content.Headers.ContentType = new MediaTypeHeaderValue("application/vnd.fitlife+json");
        return content;
    }
}
