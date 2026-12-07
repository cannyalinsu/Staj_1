using Mizan.Infrastructure.Documents;
using Mizan.Web.Account;

namespace Mizan.Web.Documents;

/// <summary>Belge görüntüsü: oturum ve firma yetkisi denetlenir (dosyalar statik sunulmaz).</summary>
public static class DocumentImageEndpoint
{
    public static void MapDocumentImages(this IEndpointRouteBuilder app) =>
        app.MapGet("/belgeler/{id:guid}/gorsel", async (Guid id, HttpContext http, DocumentService docs) =>
        {
            if (await docs.ImageAsync(http.User.UserId(), id, http.RequestAborted).ConfigureAwait(false) is not { } jpeg)
                return Results.NotFound();
            http.Response.Headers.CacheControl = "private, no-store";
            http.Response.Headers.XContentTypeOptions = "nosniff";
            return Results.File(jpeg, "image/jpeg");
        }).RequireAuthorization();
}
