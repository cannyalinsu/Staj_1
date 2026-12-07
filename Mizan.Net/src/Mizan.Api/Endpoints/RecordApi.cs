using System.Security.Claims;
using System.Text.Json;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Records;

namespace Mizan.Api.Endpoints;

public sealed record RecordRequest(JsonElement Data);

public sealed record RecordDto(Guid Id, JsonElement Data, DateTimeOffset UpdatedAt);

/// <summary>
/// Firma yan kayıtları: /api/firmalar/{firma}/kayitlar/{tur}, tur: demirbas, personel, cari. Firmayı gören herkes
/// okur ve yazar; görülemeyen firma ve bilinmeyen tür 404. İçerik mobil modelin JSON'udur (en çok 16 KB).
/// </summary>
public static class RecordApi
{
    /// <summary>Kayıt yazma ve silme: kullanıcı başına dakikada sınır.</summary>
    public const string RateLimitPolicy = "kayit";

    public static RouteGroupBuilder MapRecordApi(this RouteGroupBuilder api)
    {
        api.MapGet("/firmalar/{companyId:guid}/kayitlar/{tur}", async (Guid companyId, string tur, ClaimsPrincipal user,
            RecordService records, HttpContext http) =>
        {
            if (Kind(tur) is not { } kind) return Results.NotFound();
            var list = await records.ListAsync(user.UserId(), companyId, kind, http.RequestAborted).ConfigureAwait(false);
            return Results.Ok(list.Select(r => new RecordDto(r.Id, JsonElement.Parse(r.Data), r.UpdatedAt)));
        });

        api.MapPut("/firmalar/{companyId:guid}/kayitlar/{tur}/{id:guid}", async (Guid companyId, string tur, Guid id,
            RecordRequest request, ClaimsPrincipal user, RecordService records, HttpContext http) =>
        {
            if (Kind(tur) is not { } kind) return Results.NotFound();
            if (request.Data.ValueKind != JsonValueKind.Object)
                return Results.Problem("Kayıt bir JSON nesnesi olmalı.", statusCode: StatusCodes.Status400BadRequest);
            await records.SaveAsync(user.UserId(), companyId, kind, id, request.Data.GetRawText(), http.RequestAborted).ConfigureAwait(false);
            return Results.NoContent();
        }).RequireRateLimiting(RateLimitPolicy);

        api.MapDelete("/firmalar/{companyId:guid}/kayitlar/{tur}/{id:guid}", async (Guid companyId, string tur, Guid id,
            ClaimsPrincipal user, RecordService records, HttpContext http) =>
        {
            if (Kind(tur) is not { } kind) return Results.NotFound();
            await records.DeleteAsync(user.UserId(), companyId, kind, id, http.RequestAborted).ConfigureAwait(false);
            return Results.NoContent();
        }).RequireRateLimiting(RateLimitPolicy);

        return api;
    }

    /// <summary>URL'deki tür adı (küçük harf, Türkçe karaktersiz).</summary>
    public static RecordKind? Kind(string tur) => tur switch
    {
        "demirbas" => RecordKind.Asset,
        "personel" => RecordKind.Employee,
        "cari" => RecordKind.Move,
        _ => null,
    };
}
