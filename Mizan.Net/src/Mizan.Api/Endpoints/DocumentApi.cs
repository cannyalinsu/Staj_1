using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;

namespace Mizan.Api.Endpoints;

public static class DocumentApi
{
    /// <summary>Görüntü yükleme: kullanıcı başına eşzamanlılık sınırı.</summary>
    public const string ImageRateLimitPolicy = "gorsel";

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
            // XML ve PDF kaynağını yalnız sunucunun okuyucusu verir; istemci belgesini öyle gösteremez.
            if (request.Source is not (DocSource.Qr or DocSource.Ocr or DocSource.Manual))
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["source"] = ["Bilinmeyen kaynak."] });
            var id = await docs.CreateAsync(user.UserId(), companyId, request.Source, request.Document.ToData(), request.Submit, http.RequestAborted,
                request.RequestId).ConfigureAwait(false);
            return Results.Created($"/api/belgeler/{id}", new CreatedResponse(id));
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

        // Fiş görüntüsü: gövde ham JPEG (image/jpeg), en çok 2 MB; sürüm sorguda.
        api.MapPut("/belgeler/{id:guid}/gorsel", async (Guid id, uint surum, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            if (!string.Equals(http.Request.ContentType, "image/jpeg", StringComparison.OrdinalIgnoreCase))
                return Results.Problem("Görüntü image/jpeg olarak gönderilmeli.", statusCode: StatusCodes.Status415UnsupportedMediaType);
            var data = await ReadBodyAsync(http, JpegImage.MaxBytes).ConfigureAwait(false);
            if (data is null)
                return Results.Problem("Görüntü en çok 2 MB olabilir.", statusCode: StatusCodes.Status413PayloadTooLarge);
            var version = await docs.SaveImageAsync(user.UserId(), id, surum, data, http.RequestAborted).ConfigureAwait(false);
            return Results.Ok(new VersionResponse(version));
        }).WithMetadata(new RequestSizeLimitAttribute(JpegImage.MaxBytes + 1024)).RequireRateLimiting(ImageRateLimitPolicy);

        api.MapGet("/belgeler/{id:guid}/gorsel", async (Guid id, ClaimsPrincipal user, DocumentService docs, HttpContext http) =>
        {
            // Yalnız görüntü (JPEG; web'den yüklendiyse PNG). PDF/XML eki mobilde gösterilmez.
            if (await docs.ImageAsync(user.UserId(), id, http.RequestAborted).ConfigureAwait(false) is not { } image) return Results.NotFound();
            http.Response.Headers.CacheControl = "private, no-store";
            http.Response.Headers.XContentTypeOptions = "nosniff";
            return Results.File(image.Data, image.Kind.ContentType());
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

    /// <summary>Gövdeyi en çok <paramref name="max"/> bayt okur (tek tampon); daha büyükse null.</summary>
    private static async Task<byte[]?> ReadBodyAsync(HttpContext http, int max)
    {
        var declared = http.Request.ContentLength;
        if (declared > max) return null;
        var buffer = new byte[declared is { } n ? (int)n + 1 : max + 1];
        var total = 0;
        int read;
        while ((read = await http.Request.Body.ReadAsync(buffer.AsMemory(total), http.RequestAborted).ConfigureAwait(false)) > 0)
        {
            total += read;
            if (total > max) return null;
            if (total == buffer.Length) return null;   // bildirilen uzunluktan fazla gövde
        }
        return buffer.AsSpan(0, total).ToArray();
    }
}
