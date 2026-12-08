using Mizan.Domain.Documents;
using Mizan.Domain.Records;

namespace Mizan.Domain.Books;

/// <summary>Ücret gelir vergisi dilimi; <see cref="Top"/> null ise sınırsız (son dilim).</summary>
public sealed record TaxBracket(decimal? Top, decimal Rate);

/// <summary>
/// Yıllık bordro parametreleri (Flutter: lib/domain/payroll.dart). Her 1 Ocak (ve asgari ücret değişince) güncellenmeli.
/// </summary>
public sealed record PayrollRules(int Year, decimal MinGross, IReadOnlyList<TaxBracket> Brackets)
{
    /// <summary>SGK tavanı = asgari ücret × bu kat.</summary>
    public decimal CeilingFactor { get; init; } = 9;
    public decimal EmployeeSgk { get; init; } = 0.14m;
    public decimal EmployeeUnemployment { get; init; } = 0.01m;
    public decimal EmployerSgk { get; init; } = 0.2175m;
    public decimal EmployerUnemployment { get; init; } = 0.02m;
    public decimal StampRate { get; init; } = 0.00759m;

    public decimal Ceiling => Money.R2(MinGross * CeilingFactor);

    /// <summary>
    /// 2026: asgari ücret brüt 33.030, tavan 9 kat, tarife 190 bin / 400 bin / 1,5 milyon / 5,3 milyon.
    /// İşveren oranı kaynaklarda çelişkili (%21,75 + %2); müşavirce teyit edilmeli.
    /// </summary>
    public static readonly PayrollRules Y2026 = new(2026, 33_030m,
        [new(190_000m, 0.15m), new(400_000m, 0.20m), new(1_500_000m, 0.27m), new(5_300_000m, 0.35m), new(null, 0.40m)]);

    private static readonly IReadOnlyList<PayrollRules> All = [Y2026];

    /// <summary>Tablodaki yıl; yoksa en yakın uç yıl.</summary>
    public static PayrollRules ForYear(int year) =>
        All.FirstOrDefault(r => r.Year == year) ?? (year < All[0].Year ? All[0] : All[^1]);

    /// <summary>Yıl başından birikmiş matrah için toplam vergi.</summary>
    public decimal Tax(decimal cumulative)
    {
        var left = cumulative;
        var low = 0m;
        var output = 0m;
        foreach (var (top, rate) in Brackets)
        {
            if (left <= 0) break;
            var part = top is { } t && t - low < left ? t - low : left;
            output += part * rate;
            left -= part;
            low = top ?? low;
        }
        return output;
    }
}

/// <summary>Bir çalışanın bir aylık bordrosu.</summary>
public sealed class Payslip(EmployeeEntry employee, int year, int month)
{
    public EmployeeEntry Employee { get; } = employee;
    public int Year { get; } = year;
    public int Month { get; } = month;
    public int Days { get; internal set; }
    public decimal Gross { get; internal set; }

    /// <summary>Prime esas kazanç.</summary>
    public decimal SgkBase { get; internal set; }
    public decimal EmployeeSgk { get; internal set; }
    public decimal EmployeeUnemployment { get; internal set; }

    /// <summary>Gelir vergisi matrahı ve yıl başından birikmişi (bu ay dahil).</summary>
    public decimal TaxBase { get; internal set; }
    public decimal CumulativeBase { get; internal set; }

    /// <summary>Asgari ücret istisnası düşülmeden ve düşüldükten sonra.</summary>
    public decimal GrossTax { get; internal set; }
    public decimal TaxExemption { get; internal set; }
    public decimal IncomeTax { get; internal set; }
    public decimal Stamp { get; internal set; }
    public decimal EmployerSgk { get; internal set; }
    public decimal EmployerUnemployment { get; internal set; }
    public decimal Incentive { get; internal set; }

    public decimal Net => Money.R2(Gross - EmployeeSgk - EmployeeUnemployment - IncomeTax - Stamp);
    public decimal SgkTotal => Money.R2(EmployeeSgk + EmployeeUnemployment + EmployerSgk + EmployerUnemployment - Incentive);
    public decimal Cost => Money.R2(Gross + EmployerSgk + EmployerUnemployment - Incentive);
}

/// <summary>Bordro hesabı (Flutter: lib/domain/payroll.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class Payroll
{
    /// <summary>Teşvik puanı (2026: imalat 5, diğer 2; borcu olan işyerinde yok).</summary>
    public static int Points(this Incentive incentive) => incentive switch
    {
        Records.Incentive.Standard => 2,
        Records.Incentive.Manufacturing => 5,
        _ => 0,
    };

    /// <summary>Ayda çalıştığı gün (SGK ayı 30 gün sayılır).</summary>
    public static int DaysIn(this EmployeeEntry e, int year, int month)
    {
        ArgumentNullException.ThrowIfNull(e);
        var first = new DateOnly(year, month, 1);
        var last = TaxCalendar.MonthEnd(year, month);
        var from = e.Start > first ? e.Start : first;
        var to = e.End is { } end && end < last ? end : last;
        if (from > to) return 0;
        if (from == first && to == last) return 30;
        var d = to.DayNumber - from.DayNumber + 1;
        return d > 30 ? 30 : d;
    }

    /// <summary>Ay bordrosu; çalışmadığı ayda null. Vergi yıl başından birikimli hesaplanır.</summary>
    public static Payslip? Slip(EmployeeEntry e, int year, int month)
    {
        ArgumentNullException.ThrowIfNull(e);
        var rules = PayrollRules.ForYear(year);
        var cum = 0m;
        var cumMin = 0m;
        Payslip? output = null;
        for (var m = 1; m <= month; m++)
        {
            var days = e.DaysIn(year, m);
            if (days == 0) continue;
            var s = new Payslip(e, year, m) { Days = days };
            s.Gross = Money.R2(e.Gross * days / 30);
            var ceiling = rules.Ceiling * days / 30;
            var floor = rules.MinGross * days / 30;
            s.SgkBase = Money.R2(s.Gross > ceiling ? ceiling : s.Gross < floor ? floor : s.Gross);
            s.EmployeeSgk = Money.R2(s.SgkBase * rules.EmployeeSgk);
            s.EmployeeUnemployment = Money.R2(s.SgkBase * rules.EmployeeUnemployment);
            s.TaxBase = Money.R2(s.Gross - s.EmployeeSgk - s.EmployeeUnemployment);
            s.GrossTax = Money.R2(rules.Tax(cum + s.TaxBase) - rules.Tax(cum));
            // Asgari ücret istisnası: asgari ücretin matrahına düşen vergi kadar.
            var minBase = floor * (1 - rules.EmployeeSgk - rules.EmployeeUnemployment);
            var exempt = Money.R2(rules.Tax(cumMin + minBase) - rules.Tax(cumMin));
            s.TaxExemption = exempt > s.GrossTax ? s.GrossTax : exempt;
            s.IncomeTax = Money.R2(s.GrossTax - s.TaxExemption);
            var stamp = Money.R2((s.Gross - floor) * rules.StampRate);
            s.Stamp = stamp > 0 ? stamp : 0;
            s.EmployerSgk = Money.R2(s.SgkBase * rules.EmployerSgk);
            s.EmployerUnemployment = Money.R2(s.SgkBase * rules.EmployerUnemployment);
            s.Incentive = Money.R2(s.SgkBase * e.Incentive.Points() / 100);
            cum = Money.R2(cum + s.TaxBase);
            cumMin = Money.R2(cumMin + minBase);
            s.CumulativeBase = cum;
            if (m == month) output = s;
        }
        return output;
    }

    /// <summary>Firmanın aylık bordrosu.</summary>
    public static IReadOnlyList<Payslip> Of(IEnumerable<EmployeeEntry> staff, int year, int month)
    {
        ArgumentNullException.ThrowIfNull(staff);
        return [.. staff.Select(e => Slip(e, year, month)).OfType<Payslip>()];
    }

    /// <summary>Bordro tahakkuk kaydı (ay sonu): 770 / 335, 360, 361.</summary>
    public static IReadOnlyList<Entry> Entries(IReadOnlyCollection<Payslip> slips)
    {
        ArgumentNullException.ThrowIfNull(slips);
        if (slips.Count == 0) return [];
        decimal Sum(Func<Payslip, decimal> f) => Money.R2(slips.Sum(f));
        var taxes = Sum(s => s.IncomeTax + s.Stamp);
        var cost = Sum(s => s.Cost);
        var net = Sum(s => s.Net);
        var output = new List<Entry>
        {
            new("770", Debit: cost, Note: "Brüt ücret ve işveren primi"),
            new("335", Credit: net, Note: "Net ücretler"),
        };
        if (taxes > 0) output.Add(new("360", Credit: taxes, Note: "Gelir ve damga vergisi"));
        // Kuruş farkı kalmasın diye SGK kalemi farktan bulunur.
        output.Add(new("361", Credit: Money.R2(cost - net - taxes), Note: "SGK primleri"));
        return output;
    }
}
