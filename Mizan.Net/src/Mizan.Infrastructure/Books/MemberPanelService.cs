using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Books;

/// <summary>Bir ayın KDV hariç satış ve alış toplamı ve belge sayısı.</summary>
public sealed record MonthTotals(int Year, int Month, decimal Sales, decimal Purchases, int Count);

/// <summary>
/// Mükellefin bir firması için masa özeti: bu ay ve geçen ay, tahmini KDV (geçen ayınki bu ay beyan edilir), yaklaşan son
/// günler. Taslak ve ret dışındaki belgeler (müşavirde bekleyenler dahil) sayılır: tahmindir.
/// </summary>
public sealed record MemberCompanySummary(
    Guid Id, string Name, string? OfficeName, BookType BookType, MonthTotals Current, MonthTotals Previous,
    VatMonth CurrentVat, VatMonth PreviousVat, IReadOnlyList<Deadline> Deadlines, bool TooMany);

/// <summary>
/// Mükellef paneli: üyesi olduğu firmaların özeti. Yalnız üyelik (<c>CompanyMember</c>) üzerinden: müşavir ya da yabancı
/// bu özeti almaz (müşavirin kendi sayfaları var). Salt okunur.
/// </summary>
public sealed class MemberPanelService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Masada en çok bu kadar firma özetlenir.</summary>
    public const int CompanyLimit = 10;

    /// <summary>Son günler: önümüzdeki bu kadar gün, en çok bu kadar satır.</summary>
    public const int DeadlineDays = 30;
    public const int DeadlineLimit = 4;

    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);

    /// <summary>Hesap belge yükler: aynı anda en çok iki özet.</summary>
    private static readonly SemaphoreSlim Gate = new(2, 2);

    public DateOnly Today => DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TurkeyOffset).DateTime);

    /// <exception cref="DomainException">Sunucu meşgul.</exception>
    public async Task<IReadOnlyList<MemberCompanySummary>> SummaryAsync(Guid userId, CancellationToken ct)
    {
        var companies = await db.Companies.AsNoTracking()
            .Where(c => c.Members.Any(m => m.UserId == userId))
            .OrderBy(c => c.Name)
            .Take(CompanyLimit)
            .Select(c => new
            {
                c.Id,
                c.Name,
                c.BookType,
                Office = db.Offices.Where(o => o.Id == c.OfficeId).Select(o => o.Name).FirstOrDefault(),
            })
            .ToListAsync(ct).ConfigureAwait(false);
        if (companies.Count == 0) return [];

        if (!await Gate.WaitAsync(TimeSpan.FromSeconds(10), ct).ConfigureAwait(false))
            throw new DomainException("Şu anda başka özetler hesaplanıyor; biraz sonra tekrar deneyin.");
        try
        {
            var today = Today;
            var current = new DateOnly(today.Year, today.Month, 1);
            var previous = current.AddMonths(-1);
            var output = new List<MemberCompanySummary>();
            foreach (var c in companies)
            {
                var docs = await db.Documents.AsNoTracking()
                    .Where(d => d.CompanyId == c.Id && d.Status != DocStatus.Draft && d.Status != DocStatus.Rejected)
                    .OrderBy(d => d.Date).ThenBy(d => d.CreatedAt)
                    .Take(BooksService.DocumentLimit + 1)
                    .ToListAsync(ct).ConfigureAwait(false);
                var tooMany = docs.Count > BooksService.DocumentLimit;
                if (tooMany) docs.RemoveAt(docs.Count - 1);
                var vat = Ledger.VatMonths(docs, current.Year, current.Month, pending: true);
                output.Add(new MemberCompanySummary(c.Id, c.Name, c.Office, c.BookType,
                    Totals(docs, current), Totals(docs, previous),
                    Vat(vat, current), Vat(vat, previous),
                    [.. TaxCalendar.Deadlines(today, c.BookType, DeadlineDays).Take(DeadlineLimit)], tooMany));
            }
            return output;
        }
        finally
        {
            Gate.Release();
        }
    }

    /// <summary>Ayın KDV'si; ilk belgeden önceki (ya da yalnız gelecek tarihli belge varsa) ay boştur.</summary>
    private static VatMonth Vat(IReadOnlyList<VatMonth> months, DateOnly month) =>
        months.FirstOrDefault(v => v.Year == month.Year && v.Month == month.Month) ?? new VatMonth(month.Year, month.Month);

    private static MonthTotals Totals(IEnumerable<Document> docs, DateOnly month)
    {
        var inMonth = docs.Where(d => d.Day.Year == month.Year && d.Day.Month == month.Month).ToList();
        return new MonthTotals(month.Year, month.Month,
            Money.R2(inMonth.Where(d => d.IsSale).Sum(d => d.BaseTotal)),
            Money.R2(inMonth.Where(d => !d.IsSale).Sum(d => d.BaseTotal)),
            inMonth.Count);
    }
}
