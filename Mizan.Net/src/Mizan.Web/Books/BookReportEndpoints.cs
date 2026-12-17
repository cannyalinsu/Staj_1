using System.Globalization;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;
using Mizan.Infrastructure.Books;
using Mizan.Infrastructure.Exports;
using Mizan.Web.Account;
using Mizan.Web.Exports;

namespace Mizan.Web.Books;

/// <summary>
/// Defter raporlarını indirme (Excel ya da CSV): yevmiye, mizan, muavin, mali tablolar, işletme defteri özeti, elle fişler.
/// Yalnız firmanın müşavirleri (<see cref="BooksService.LoadAsync"/> denetler; görülemeyen firma 404). Ekranla aynı
/// hesap; ekrandaki 3.000 satır sınırı dosyada yok (belge sınırı 50.000 BooksService'te).
/// </summary>
public static class BookReportEndpoints
{
    private static readonly PostingConfig Config = new();

    public static string Url(Guid companyId, string view, int year, int month, string? account, bool csv = false) =>
        $"/firmalar/{companyId}/defter/indir?sekme={view}&yil={year}&ay={month}"
        + (account is null ? "" : "&hesap=" + Uri.EscapeDataString(account)) + (csv ? "&bicim=csv" : "");

    public static void MapBookReports(this IEndpointRouteBuilder app)
    {
        app.MapGet("/firmalar/{companyId:guid}/defter/indir", async Task<IResult> (Guid companyId, string? sekme, int? yil, int? ay,
            string? hesap, string? bicim, HttpContext http, BooksService books) =>
        {
            if (yil is not (>= 2000 and <= 2100) || ay is not (>= 0 and <= 12)) return TypedResults.NotFound();
            if (sekme is not ("yevmiye" or "mizan" or "muavin" or "tablolar" or "fisler")) return TypedResults.NotFound();
            if (bicim is not (null or "xlsx" or "csv")) return TypedResults.NotFound();
            int year = yil.Value, month = ay.Value;
            var from = new DateOnly(year, month == 0 ? 1 : month, 1);
            var to = month == 0 ? new DateOnly(year, 12, 31) : TaxCalendar.MonthEnd(year, month);
            ExportTable? table = null;
            string stem = sekme;
            BooksData? data;
            try
            {
                data = await books.LoadAsync(http.User.UserId(), companyId, http.RequestAborted, d =>
                {
                    if (sekme == "fisler")
                    {
                        table = BookReports.ManualEntries(d.ManualEntries.Where(e => e.Date >= from && e.Date <= to));
                        return;
                    }
                    var journal = Ledger.Journal(d.Documents, d.Assets, d.Company, Config, from, to, d.Employees, d.Moves, d.ManualEntries);
                    var trial = Ledger.TrialBalance(journal.Where(l => !l.IsClosing));
                    switch (sekme)
                    {
                        case "mizan":
                            table = BookReports.Trial(trial);
                            break;
                        case "muavin":
                            var all = journal.Any(l => l.IsClosing) ? Ledger.TrialBalance(journal) : trial;
                            var account = all.Any(r => r.Account == hesap) ? hesap : (all.Count > 0 ? all[0].Account : null);
                            if (account is null) return; // hareket yok: boş dosya yerine 404
                            table = BookReports.Ledger(account, Ledger.LedgerOf(journal, account));
                            stem = "muavin-" + account;
                            break;
                        case "tablolar":
                            table = d.Company.BookType == BookType.Balance
                                ? BookReports.Statements(Ledger.Income(trial), Ledger.Balance(trial))
                                : BookReports.BookSummary(Ledger.BookSummary(d.Documents, year));
                            break;
                        default:
                            table = BookReports.Journal(journal);
                            break;
                    }
                });
            }
            catch (DomainException ex)
            {
                return TypedResults.Problem(ex.Message, statusCode: StatusCodes.Status422UnprocessableEntity);
            }
            if (data is null || table is null) return TypedResults.NotFound();
            var name = $"{stem}-{year}{(month == 0 ? "" : "-" + month.ToString("00", CultureInfo.InvariantCulture))}";
            http.Response.Headers.CacheControl = "private, no-store";
            http.Response.Headers.XContentTypeOptions = "nosniff";
            return bicim == "csv"
                ? TypedResults.File(Csv.Bytes(table.ToCsv(";"), cp1254: false), "text/csv; charset=utf-8", name + ".csv")
                : TypedResults.File(XlsxWriter.Write(table), ExportService.XlsxContentType, name + ".xlsx");
        }).RequireAuthorization(AppPolicies.Advisor).RequireRateLimiting(ExportEndpoints.RateLimitPolicy);
    }
}
