using System.Security.Claims;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;

namespace Mizan.Api.Endpoints;

public static class DocumentApi
{
    public static RouteGroupBuilder MapDocumentApi(this RouteGroupBuilder api)
    {
        // --- Mükellef ve müşavir: firmayı gören herkes ---

        api.MapGet("/firmalar/{companyId:guid}/belgeler", async (Guid companyId, string? durum, int? adet,
            ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            DocStatus? status = null;
            if (durum is not null)
            {
                // JSON'daki adla aynı (sent, question...); sayı kabul edilmez.
                var name = Enum.GetNames<DocStatus>().FirstOrDefault(n => string.Equals(n, durum, StringComparison.OrdinalIgnoreCase));
                if (name is null)
                    return Results.ValidationProblem(new Dictionary<string, string[]> { ["durum"] = ["Bilinmeyen durum."] });
                status = Enum.Parse<DocStatus>(name);
            }
            var rows = await docs.ListAsync(user.UserId(), companyId, status, adet ?? 100, http.RequestAborted).ConfigureAwait(false);
            return Results.Ok(rows.Select(r => DocumentDto.From(r.Document, r.Version)).ToList());
        });

        api.MapPost("/firmalar/{companyId:guid}/belgeler", async (Guid companyId, CreateDocumentRequest request,
            ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            var id = await docs.CreateAsync(user.UserId(), companyId, request.Source, request.Document.ToData(), request.Submit, http.RequestAborted,
                request.RequestId).ConfigureAwait(false);
            return TypedResults.Created($"/api/belgeler/{id}", new CreatedResponse(id));
        });

        api.MapGet("/belgeler/{id:guid}", async (Guid id, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
            await docs.GetAsync(user.UserId(), id, http.RequestAborted).ConfigureAwait(false) is { } view
                ? Results.Ok(DocumentDto.From(view))
                : Results.NotFound());

        api.MapPut("/belgeler/{id:guid}", async (Guid id, UpdateDocumentRequest request, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            var version = await docs.UpdateAsync(user.UserId(), id, request.Document.ToData(), request.Version, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new VersionResponse(version));
        });

        api.MapPost("/belgeler/{id:guid}/gonder", async (Guid id, VersionRequest request, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            var version = await docs.SubmitAsync(user.UserId(), id, request.Version, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new VersionResponse(version));
        });

        api.MapDelete("/belgeler/{id:guid}", async (Guid id, uint surum, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            await docs.DeleteAsync(user.UserId(), id, surum, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.NoContent();
        });

        // --- Yalnız müşavir (servis rolü denetler; değilse 404) ---

        api.MapGet("/firmalar/{companyId:guid}/kuyruk", async (Guid companyId, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
            await docs.QueueAsync(user.UserId(), companyId, http.RequestAborted).ConfigureAwait(false) is { } inbox
                ? Results.Ok(inbox)
                : Results.NotFound());

        api.MapPost("/firmalar/{companyId:guid}/kuyruk/onay", async (Guid companyId, BulkApproveRequest request,
            ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
            TypedResults.Ok(await docs.ApproveAsync(user.UserId(), companyId,
                [.. request.Items.Select(p => (p.Id, p.Version))], http.RequestAborted).ConfigureAwait(false)));

        api.MapPost("/belgeler/{id:guid}/onay", async (Guid id, VersionRequest request, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            var version = await docs.ApproveOneAsync(user.UserId(), id, request.Version, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new VersionResponse(version));
        });

        api.MapPost("/belgeler/{id:guid}/soru", async (Guid id, NoteRequest request, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            var version = await docs.AskAsync(user.UserId(), id, request.Note, request.Version, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new VersionResponse(version));
        });

        api.MapPost("/belgeler/{id:guid}/ret", async (Guid id, NoteRequest request, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            var version = await docs.RejectAsync(user.UserId(), id, request.Note, request.Version, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new VersionResponse(version));
        });

        return api;
    }
}
