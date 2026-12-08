using System.Globalization;
using Microsoft.AspNetCore.Components;
using Mizan.Domain;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Books;
using Mizan.Web.Components.Common;

namespace Mizan.Web.Books;

/// <summary>
/// Defter sayfalarının (defter, beyanname, bordro, cari) ortak tabanı: firmanın verisini yükler, görülemeyen firmada 404,
/// sınır aşımı ya da yoğunlukta iletiyi gösterir. Sayfalar yalnız okur; hesaplar <c>Mizan.Domain.Books</c>'ta.
/// </summary>
public abstract class BooksPage : AppPage
{
    protected static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");
    protected static readonly PostingConfig Config = new();

    [Inject] protected BooksService Books { get; set; } = default!;
    [Inject] protected NavigationManager Nav { get; set; } = default!;

    [Parameter] public Guid Id { get; set; }

    protected BooksData? Data { get; private set; }
    protected string? Error { get; private set; }
    protected string CompanyName { get; private set; } = "";

    /// <summary>
    /// Veriyi yükler ve <paramref name="compute"/>'u sunucunun defter kilidi içinde çalıştırır; görülemeyen firmada 404,
    /// sınır aşımı ya da yoğunlukta <see cref="Error"/>.
    /// </summary>
    protected async Task LoadAsync(Action<BooksData> compute)
    {
        try
        {
            Data = await Books.LoadAsync(await UserIdAsync(), Id, Aborted, compute);
        }
        catch (DomainException ex)
        {
            Error = ex.Message;
            return;
        }
        if (Data is null)
        {
            Nav.NotFound();
            return;
        }
        CompanyName = Data.Company.Name;
    }

    /// <summary>"2026-05" ya da boş: geçen ay (beyanlar bir önceki ayın).</summary>
    protected DateOnly MonthOr(string? text)
    {
        if (Mizan.Web.Exports.ExportEndpoints.ParseMonth(text) is { } m) return m;
        var today = Books.Today;
        return new DateOnly(today.Year, today.Month, 1).AddMonths(-1);
    }

    protected static string MonthText(DateOnly month) => month.ToString("yyyy-MM", CultureInfo.InvariantCulture);

    protected static string MonthName(DateOnly month) => month.ToString("MMMM yyyy", Tr);
}
