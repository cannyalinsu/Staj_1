using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;
using Mizan.Web.Account;

namespace Mizan.Web.Documents;

/// <summary>
/// Belge dosyası: oturum ve firma yetkisi denetlenir (dosyalar statik sunulmaz). Görüntü sayfada gösterilir;
/// PDF ve XML yalnız indirilir (sitenin içinde açılıp betik çalıştıramaz).
/// </summary>
public static class DocumentImageEndpoint
{
    public static void MapDocumentImages(this IEndpointRouteBuilder app)
    {
        app.MapGet("/belgeler/{id:guid}/gorsel", async (Guid id, HttpContext http, DocumentService docs) =>
        {
            if (await docs.ImageAsync(http.User.UserId(), id, http.RequestAborted).ConfigureAwait(false) is not { } image)
                return Results.NotFound();
            Protect(http);
            return Results.File(image.Data, image.Kind.ContentType());
        }).RequireAuthorization();

        app.MapGet("/belgeler/{id:guid}/dosya", async (Guid id, HttpContext http, DocumentService docs) =>
        {
            if (await docs.FileAsync(http.User.UserId(), id, http.RequestAborted).ConfigureAwait(false) is not { } file)
                return Results.NotFound();
            Protect(http);
            return Results.File(file.Data, file.Kind.ContentType(), "belge-" + id.ToString("N")[..8] + file.Kind.Extension());
        }).RequireAuthorization();
    }

    private static void Protect(HttpContext http)
    {
        http.Response.Headers.CacheControl = "private, no-store";
        http.Response.Headers.XContentTypeOptions = "nosniff";
        // Tarayıcı dosyayı yine de açarsa: betik yok, başka kaynak yüklenmez, ayrı köken.
        http.Response.Headers.ContentSecurityPolicy = "default-src 'none'; style-src 'unsafe-inline'; sandbox";
    }
}
