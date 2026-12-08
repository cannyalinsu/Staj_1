using System.Globalization;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Books;

/// <summary>Gösterilecek hatırlatma. <see cref="At"/> Türkiye saatiyle.</summary>
/// <param name="Id">Aynı hatırlatma her kurulumda aynı numarayı alır (yyyymmdd·10 + tür).</param>
public sealed record Reminder(long Id, DateTime At, string Title, string Body);

/// <summary>Hatırlatmanın dayandığı sayılar: müşavirde kuyruk, mükellefte gönderilmemiş ve notlu belgeler.</summary>
public sealed record ReminderCounts(int Waiting = 0, int WaitingFirms = 0, int Drafts = 0, int Asked = 0)
{
    public static ReminderCounts Of(IEnumerable<Document> docs)
    {
        ArgumentNullException.ThrowIfNull(docs);
        var list = docs.ToList();
        var waiting = list.Where(d => d.Status.InQueue()).ToList();
        return new(waiting.Count, waiting.Select(d => d.CompanyId).Distinct().Count(),
            list.Count(d => d.Status == DocStatus.Draft), list.Count(d => d.Status is DocStatus.Question or DocStatus.Rejected));
    }
}

/// <summary>Hatırlatmalar (Flutter: lib/domain/reminders.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class Reminders
{
    /// <summary>
    /// Sayılar kurulduğu andaki durumdur. Bundan uzak bir günde sayı eskimiş olur, o yüzden yalnız genel cümle yazılır.
    /// </summary>
    private static readonly TimeSpan Fresh = TimeSpan.FromDays(7);

    /// <summary>
    /// Mükellef: ay sonundan 3 gün önce ve ayın son günü, gönderilmemiş belge hatırlatması. Müşavir: KDV son gününden
    /// 5 gün ve 1 gün önce, onay bekleyen belgesi olan firma sayısı. Saat 10.00; geçmişte kalanlar atlanır.
    /// <paramref name="now"/> ile <paramref name="days"/> gün sonrası arası döner.
    /// </summary>
    public static IReadOnlyList<Reminder> For(DateTime now, bool advisor, ReminderCounts counts, int days = 62)
    {
        ArgumentNullException.ThrowIfNull(counts);
        var end = now.AddDays(days);
        var output = new List<Reminder>();
        bool IsFresh(DateTime at) => at - now < Fresh;
        void Add(DateOnly day, int kind, string title, string body)
        {
            var at = day.ToDateTime(new TimeOnly(10, 0));
            if (at <= now || at > end) return;
            output.Add(new(((long)day.Year * 10000 + day.Month * 100 + day.Day) * 10 + kind, at, title, body));
        }

        string N(int n) => n.ToString(CultureInfo.InvariantCulture);
        if (advisor)
        {
            // KDV son günü bütün defter türlerinde aynı (izleyen ayın 28'i, iş gününe kayar).
            var kdv = TaxCalendar.Deadlines(DateOnly.FromDateTime(now), BookType.Balance, days + 6)
                .Where(d => d.Title.StartsWith("KDV", StringComparison.Ordinal));
            foreach (var d in kdv)
            {
                foreach (var (before, kind) in new[] { (5, 1), (1, 2) })
                {
                    var day = d.Date.AddDays(-before);
                    var left = before == 1 ? "Yarın KDV beyanının son günü" : $"KDV beyanına {N(before)} gün kaldı";
                    var at = day.ToDateTime(new TimeOnly(10, 0));
                    var body = !IsFresh(at)
                        ? $"{d.Detail} dönemi. Onay bekleyen belgeleri kontrol edin."
                        : counts.WaitingFirms == 0
                            ? $"{d.Detail} dönemi. Kuyrukta onay bekleyen belge yok."
                            : $"{N(counts.WaitingFirms)} firmada {N(counts.Waiting)} belge onay bekliyor.";
                    Add(day, kind, left, body);
                }
            }
        }
        else
        {
            for (var m = new DateOnly(now.Year, now.Month, 1); m.ToDateTime(TimeOnly.MinValue) <= end; m = m.AddMonths(1))
            {
                var last = TaxCalendar.MonthEnd(m.Year, m.Month);
                foreach (var (day, kind, title) in new[] { (last.AddDays(-3), 3, "Ay bitiyor"), (last, 4, "Bugün ayın son günü") })
                {
                    var at = day.ToDateTime(new TimeOnly(10, 0));
                    var parts = new List<string>();
                    if (IsFresh(at) && counts.Drafts > 0) parts.Add($"{N(counts.Drafts)} belge gönderilmedi");
                    if (IsFresh(at) && counts.Asked > 0) parts.Add($"{N(counts.Asked)} belgede müşavirin notu var");
                    var body = parts.Count == 0 ? "Bu ayın fiş ve faturalarını müşavirine gönderdin mi?" : $"{string.Join(", ", parts)}.";
                    Add(day, kind, title, body);
                }
            }
        }
        return [.. output.OrderBy(r => r.At)];
    }
}
