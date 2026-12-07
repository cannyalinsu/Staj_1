using Microsoft.AspNetCore.Antiforgery;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Web.Account;

namespace Mizan.Web.Development;

/// <summary>
/// Yalnız geliştirme ortamı: mobil uygulama .NET API'ye bağlanana kadar kuyruğu denemek için örnek belgeler.
/// Program.cs bu uç noktayı yalnız Development'ta eşler; yayında yoktur.
/// </summary>
public static class DemoDocuments
{
    public const string Path = "/gelistirme/firmalar/{companyId:guid}/ornek-belgeler";

    public static IEndpointRouteBuilder MapDemoDocuments(this IEndpointRouteBuilder app)
    {
        app.MapPost(Path, async Task<IResult> (Guid companyId, HttpContext http, IAntiforgery antiforgery,
            DocumentService documents, TimeProvider clock) =>
        {
            if (!await antiforgery.IsRequestValidAsync(http).ConfigureAwait(false)) return TypedResults.BadRequest();
            var userId = http.User.UserId();
            var today = DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TimeSpan.FromHours(3)).DateTime);
            try
            {
                foreach (var (source, data) in Samples(today))
                    await documents.CreateAsync(userId, companyId, source, data, submit: true, http.RequestAborted).ConfigureAwait(false);
            }
            catch (CompanyNotFoundException)
            {
                return TypedResults.NotFound();
            }
            return TypedResults.LocalRedirect($"/firmalar/{companyId}/kuyruk");
        }).RequireAuthorization().DisableAntiforgery();
        return app;
    }

    private static IEnumerable<(DocSource, DocumentData)> Samples(DateOnly today)
    {
        DocumentData Purchase(string party, string? taxId, string number, int daysAgo, VatLine[] lines, decimal? total,
            Category category, Payment payment = Payment.Card, DocType type = DocType.Receipt, string[]? uncertain = null) =>
            new(Direction.Purchase, type, party, taxId, null, number, type == DocType.Receipt ? "0123" : null, null,
                today.AddDays(-daysAgo), lines, total, payment, category, uncertain);

        // Kurgusal satıcılar; vergi numaraları sağlama toplamı geçerli olacak şekilde üretilir.
        var petrol = Valid("123456781", 10);
        yield return (DocSource.Qr, Purchase("Akdeniz Petrol", petrol, "0045", 1, [VatLine.FromGross(20, 2_400m)], 2_400m, Category.Fuel));
        yield return (DocSource.Ocr, Purchase("Moda Market", Valid("234567812", 10), "0812", 2,
            [VatLine.FromGross(1, 412.50m), VatLine.FromGross(20, 186.40m)], 598.90m, Category.Market));
        yield return (DocSource.Ocr, Purchase("Çınar Lokanta", Valid("345678123", 10), "1203", 2, [VatLine.FromGross(10, 1_350m)], 1_350m, Category.Food));
        yield return (DocSource.Ocr, Purchase("Kırtasiye Dünyası", Valid("456781234", 10), "0077", 3, [VatLine.FromGross(20, 640m)], 650m,
            Category.Office, uncertain: ["total"]));
        yield return (DocSource.Qr, Purchase("Teknik Bilgisayar", Valid("567812345", 10), "3390", 4, [VatLine.FromGross(20, 18_000m)], 18_000m, Category.Fixture));
        yield return (DocSource.Manual, Purchase("Av. Deniz Arslan", Valid("102030405", 10), "A-17", 5,
            [new VatLine(20, 10_000m, 2_000m)], 10_000m, Category.Service, Payment.Bank, DocType.Freelance));
        yield return (DocSource.Qr, Purchase("Akdeniz Petrol", petrol, "0045", 1, [VatLine.FromGross(20, 2_400m)], 2_400m, Category.Fuel));
    }

    /// <summary>Verilen 9 haneli gövdeye geçerli kontrol hane(ler)i ekler: VKN (10) ya da TCKN (11).</summary>
    private static string Valid(string body, int length) =>
        Enumerable.Range(0, length == 10 ? 10 : 100)
            .Select(n => body + n.ToString(length == 10 ? "0" : "00", System.Globalization.CultureInfo.InvariantCulture))
            .First(s => length == 10 ? Mizan.Domain.TaxIds.TaxId.IsValidVkn(s) : Mizan.Domain.TaxIds.TaxId.IsValidTckn(s));
}
