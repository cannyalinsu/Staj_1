using System.Globalization;
using Mizan.Domain;
using Mizan.Infrastructure.Exports;
using Mizan.Web.Account;

namespace Mizan.Web.Exports;

/// <summary>
/// Aktarım dosyası indirme: yalnız firmanın müşaviri (servis denetler, görülemeyen firma 404). Durum değiştirmez;
/// "aktarıldı" işareti sayfadaki form (antiforgery) ile verilir.
/// </summary>
public static class ExportEndpoints
{
    public const string RateLimitPolicy = "aktarim";

    public static string Slug(ExportKind kind) => kind switch
    {
        ExportKind.Journal => "yevmiye",
        ExportKind.Invoices => "faturalar",
        _ => "kdv-listesi",
    };

    public static string Url(Guid companyId, ExportKind kind, DateOnly month, ExportFormat format, bool includeExported) =>
        $"/firmalar/{companyId}/aktarim/{Slug(kind)}?ay={Month(month)}&bicim={(format == ExportFormat.Xlsx ? "xlsx" : "csv")}"
        + (includeExported ? "&dahil=1" : "");

    public static string Month(DateOnly month) => month.ToString("yyyy-MM", CultureInfo.InvariantCulture);

    /// <summary>"2026-05" → 1 Mayıs 2026; geçersizse null.</summary>
    public static DateOnly? ParseMonth(string? text) =>
        DateOnly.TryParseExact(text + "-01", "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)
        && d.Year is >= 2000 and <= 2100 ? d : null;

    public static void MapExports(this IEndpointRouteBuilder app)
    {
        app.MapGet("/firmalar/{companyId:guid}/aktarim/{kind}", async Task<IResult> (Guid companyId, string kind, string? ay, string? bicim,
            int? dahil, HttpContext http, ExportService exports) =>
        {
            ExportKind? parsed = kind switch
            {
                "yevmiye" => ExportKind.Journal,
                "faturalar" => ExportKind.Invoices,
                "kdv-listesi" => ExportKind.VatList,
                _ => null,
            };
            ExportFormat? format = bicim switch
            {
                null or "xlsx" => ExportFormat.Xlsx,
                "csv" => ExportFormat.Csv,
                _ => null,
            };
            if (parsed is null || format is null || ParseMonth(ay) is not { } month) return TypedResults.NotFound();
            ExportFile? file;
            try
            {
                file = await exports.BuildAsync(http.User.UserId(), companyId, parsed.Value, format.Value, month, dahil == 1,
                    http.RequestAborted).ConfigureAwait(false);
            }
            catch (DomainException ex)
            {
                return TypedResults.Problem(ex.Message, statusCode: StatusCodes.Status422UnprocessableEntity);
            }
            if (file is null) return TypedResults.NotFound();
            http.Response.Headers.CacheControl = "private, no-store";
            http.Response.Headers.XContentTypeOptions = "nosniff";
            return TypedResults.File(file.Data, file.ContentType, file.Name);
        }).RequireAuthorization(AppPolicies.Advisor).RequireRateLimiting(RateLimitPolicy);
    }
}
