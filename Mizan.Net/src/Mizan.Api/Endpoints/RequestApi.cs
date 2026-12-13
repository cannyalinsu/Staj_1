using System.Security.Claims;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;

namespace Mizan.Api.Endpoints;

public sealed record RequestDto(
    Guid Id, Guid CompanyId, string CompanyName, string Title, string? Note, DateOnly? Due, RequestStatus Status,
    bool Cancelled, Guid? DocumentId, string? Reply, DateTimeOffset CreatedAt, uint Version);

public sealed record RequestAnswer(Guid? DocumentId, string? Reply, uint Version);

/// <summary>
/// Eksik belge istekleri (mobil): firmayı gören herkes listeler ve açık isteği yanıtlar. İsteği açma, kapatma
/// ve yeniden açma yalnız web'de (müşavir). Görülemeyen istek 404.
/// </summary>
public static class RequestApi
{
    public static RouteGroupBuilder MapRequestApi(this RouteGroupBuilder api)
    {
        // durum: JSON'daki adla (open, answered, closed); verilmezse hepsi.
        api.MapGet("/istekler", async (Guid? firma, string? durum, ClaimsPrincipal user, RequestService requests, HttpContext http) =>
        {
            RequestStatus? status = durum switch
            {
                null or "" => null,
                "open" => RequestStatus.Open,
                "answered" => RequestStatus.Answered,
                "closed" => RequestStatus.Closed,
                _ => (RequestStatus)(-1),
            };
            if (status == (RequestStatus)(-1)) return Results.Problem("Durum geçersiz.", statusCode: StatusCodes.Status400BadRequest);
            var list = await requests.ListAsync(user.UserId(), status, firma, http.RequestAborted).ConfigureAwait(false);
            return Results.Ok(list.Select(ToDto));
        });

        api.MapPost("/istekler/{id:guid}/yanit", async (Guid id, RequestAnswer answer, ClaimsPrincipal user, RequestService requests, HttpContext http) =>
        {
            var userId = user.UserId();
            await requests.AnswerAsync(userId, id, answer.DocumentId, answer.Reply, answer.Version, http.RequestAborted).ConfigureAwait(false);
            var view = await requests.GetAsync(userId, id, http.RequestAborted).ConfigureAwait(false);
            return view is null ? Results.NotFound() : Results.Ok(ToDto(view));
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        return api;
    }

    private static RequestDto ToDto(RequestView v) => new(
        v.Request.Id, v.Request.CompanyId, v.CompanyName, v.Request.Title, v.Request.Note, v.Request.Due, v.Request.Status,
        v.Request.Cancelled, v.Request.DocumentId, v.Request.Reply, v.Request.CreatedAt, v.Version);
}
