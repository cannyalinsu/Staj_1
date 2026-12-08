using Mizan.Domain.Companies;

namespace Mizan.Domain.Books;

/// <summary>Vergi takviminde bir son gün.</summary>
public sealed record Deadline(DateOnly Date, string Title, string Detail);

/// <summary>Beyan ve bildirim son günleri (Flutter: lib/domain/calendar.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class TaxCalendar
{
    public static readonly IReadOnlyList<string> MonthNames =
        ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"];

    /// <summary>"Kasım 2026"</summary>
    public static string Period(int year, int month) => $"{MonthNames[month - 1]} {year}";

    /// <summary>Hafta sonuna düşen son gün izleyen pazartesiye kayar (resmî tatiller hesaba katılmaz).</summary>
    public static DateOnly Workday(DateOnly d) => d.DayOfWeek switch
    {
        DayOfWeek.Saturday => d.AddDays(2),
        DayOfWeek.Sunday => d.AddDays(1),
        _ => d,
    };

    /// <summary>Ayın son günü.</summary>
    public static DateOnly MonthEnd(int year, int month) => new(year, month, DateTime.DaysInMonth(year, month));

    /// <summary>
    /// <paramref name="from"/> gününden sonraki <paramref name="days"/> gün içindeki beyan ve bildirim son günleri.
    /// Kurallar: KDV izleyen ayın 28'i, muhtasar 26'sı, Ba-Bs ay sonu, geçici vergi 17 Mayıs/Ağustos/Kasım,
    /// yıllık gelir vergisi Mart sonu, kurumlar vergisi Nisan sonu. Uzatmalar ayrıca izlenmeli.
    /// </summary>
    public static IReadOnlyList<Deadline> Deadlines(DateOnly from, BookType book, int days = 120)
    {
        var end = from.AddDays(days);
        var output = new List<Deadline>();
        for (var p = new DateOnly(from.Year, from.Month, 1).AddMonths(-2); p < end; p = p.AddMonths(1))
        {
            var period = Period(p.Year, p.Month);
            var next = p.AddMonths(1);
            output.Add(new(Workday(new DateOnly(next.Year, next.Month, 26)), "Muhtasar ve prim hizmet", $"{period} · stopaj ya da personel varsa"));
            output.Add(new(Workday(new DateOnly(next.Year, next.Month, 28)), "KDV beyannamesi ve ödemesi", period));
            if (book != BookType.Freelance)
                output.Add(new(Workday(MonthEnd(next.Year, next.Month)), "Form Ba-Bs", $"{period} · sınır teyit edilmeli"));
        }
        for (var y = from.Year - 1; y <= end.Year; y++)
        {
            output.Add(new(Workday(new DateOnly(y, 5, 17)), "Geçici vergi", $"{y} Ocak–Mart"));
            output.Add(new(Workday(new DateOnly(y, 8, 17)), "Geçici vergi", $"{y} Nisan–Haziran"));
            output.Add(new(Workday(new DateOnly(y, 11, 17)), "Geçici vergi", $"{y} Temmuz–Eylül"));
            output.Add(book == BookType.Balance
                ? new(Workday(new DateOnly(y, 4, 30)), "Yıllık kurumlar/gelir vergisi", $"{y - 1} yılı")
                : new(Workday(new DateOnly(y, 3, 31)), "Yıllık gelir vergisi", $"{y - 1} yılı"));
        }
        return [.. output.Where(d => d.Date >= from && d.Date <= end).OrderBy(d => d.Date)];
    }
}
