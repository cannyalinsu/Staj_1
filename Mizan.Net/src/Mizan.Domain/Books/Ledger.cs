using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;
using Mizan.Domain.TaxIds;

namespace Mizan.Domain.Books;

/// <summary>
/// Yevmiye defterinin bir satırı. Belgeden geldiyse <paramref name="DocumentId"/>, elle fişse <paramref name="ManualId"/>;
/// <paramref name="Kind"/> fişin türü (belge ve yan kayıt satırında <see cref="ManualKind.Manual"/>).
/// </summary>
public sealed record JournalLine(DateOnly Date, Entry Entry, string Text, Guid? DocumentId = null, Guid? ManualId = null,
    ManualKind Kind = ManualKind.Manual)
{
    /// <summary>Yıl sonu kapanış kaydı mı (31.12'deki yansıtma, 690, devir ve kapanış fişi): mizan ve tablolar kapanış öncesini gösterir.</summary>
    public bool IsClosing => Kind is ManualKind.YearEnd or ManualKind.Closing;
}

/// <summary>Mizan satırı.</summary>
public sealed class TrialRow(string account)
{
    public string Account { get; } = account;
    public decimal Debit { get; internal set; }
    public decimal Credit { get; internal set; }
    public string Name => Posting.NameOf(Account);
    public decimal Balance => Money.R2(Debit - Credit);
}

public sealed record IncomeStatement(decimal Sales, decimal Expenses, decimal Kkeg, decimal Profit, decimal Taxable);

public sealed record BalanceSheet(IReadOnlyDictionary<string, decimal> Groups, decimal Assets, decimal Liabilities, decimal Result);

public sealed record BookMonth(int Month, decimal Income, decimal Expense);

/// <summary>KDV oranının matrahı ve vergisi.</summary>
public sealed record VatAmount(decimal Base, decimal Vat);

/// <summary>Bir ayın KDV hesabı.</summary>
public sealed class VatMonth(int year, int month)
{
    public int Year { get; } = year;
    public int Month { get; } = month;
    internal SortedDictionary<int, VatAmount> Rates { get; } = [];
    public IReadOnlyDictionary<int, VatAmount> Calculated => Rates;
    public decimal Deductible { get; internal set; }
    public decimal CarryIn { get; internal set; }

    public decimal CalculatedTotal => Money.R2(Rates.Values.Sum(v => v.Vat));
    public decimal Net => Money.R2(CalculatedTotal - Deductible - CarryIn);
    public decimal Payable => Net > 0 ? Net : 0;
    public decimal CarryOut => Net < 0 ? -Net : 0;
}

/// <summary>Form Ba (alış) / Bs (satış) satırı.</summary>
public sealed class BabsRow(bool sale, string taxId, string name)
{
    public bool Sale { get; } = sale;
    public string TaxId { get; } = taxId;
    public string Name { get; } = name;
    public int Count { get; internal set; }
    public decimal Base { get; internal set; }
}

/// <summary>
/// Defterler ve raporlar (Flutter: lib/domain/reports.dart; aynı girdi aynı sonucu vermeli). Aynı günlü satırlar
/// eklendikleri sırada kalır (kararlı sıralama; Dart'ın sıralaması kararlı değil, mizan ve bakiyeler etkilenmez).
/// </summary>
public static class Ledger
{
    public static readonly IReadOnlyDictionary<string, string> BalanceGroups = new Dictionary<string, string>
    {
        ["1"] = "Dönen varlıklar",
        ["2"] = "Duran varlıklar",
        ["3"] = "Kısa vadeli yabancı kaynaklar",
        ["4"] = "Uzun vadeli yabancı kaynaklar",
        ["5"] = "Özkaynaklar",
    };

    /// <summary>Kayda girmiş belgeler, yıl sonu amortismanları, ay sonu bordroları ve cari hareketlerden yevmiye.</summary>
    public static IReadOnlyList<JournalLine> Journal(
        IEnumerable<Document> docs, IEnumerable<AssetEntry> assets, Company company, PostingConfig config, DateOnly from, DateOnly to,
        IReadOnlyCollection<EmployeeEntry>? employees = null, IEnumerable<MoveEntry>? moves = null, IEnumerable<ManualEntry>? manual = null)
    {
        ArgumentNullException.ThrowIfNull(docs);
        ArgumentNullException.ThrowIfNull(assets);
        bool Inside(DateOnly t) => t >= from && t <= to;
        var output = new List<JournalLine>();
        var manualEntries = manual?.Where(f => Inside(f.Date)).ToList() ?? [];
        // Açılış fişi gününün ilk kaydıdır (sıralama kararlı: önce eklenen önde kalır).
        foreach (var f in manualEntries.Where(f => f.Kind == ManualKind.Opening)) AddManual(f);
        foreach (var d in docs)
        {
            if (!d.Status.Booked() || !Inside(d.Day)) continue;
            foreach (var e in Posting.Suggest(d, company, config))
                output.Add(new(d.Day, e, $"{d.Title} · {(d.IsSale ? "Satış" : d.Category.Label())}", d.Id));
        }
        foreach (var a in assets)
        {
            for (var y = from.Year; y <= to.Year; y++)
            {
                var end = new DateOnly(y, 12, 31);
                if (!Inside(end)) continue;
                foreach (var e in Depreciation.Entries(a, y)) output.Add(new(end, e, "Yıl sonu amortisman"));
            }
        }
        if (employees is { Count: > 0 })
        {
            for (var t = new DateOnly(from.Year, from.Month, 1); t <= to; t = t.AddMonths(1))
            {
                var end = TaxCalendar.MonthEnd(t.Year, t.Month);
                if (!Inside(end)) continue;
                foreach (var e in Payroll.Entries(Payroll.Of(employees, t.Year, t.Month)))
                    output.Add(new(end, e, $"{TaxCalendar.MonthNames[t.Month - 1]} bordrosu"));
            }
        }
        foreach (var m in moves ?? [])
        {
            foreach (var (date, entries) in Cari.MoveEntries(m))
            {
                if (!Inside(date)) continue;
                foreach (var e in entries) output.Add(new(date, e, $"{m.PartyName} · {m.Kind.Label()}"));
            }
        }
        foreach (var f in manualEntries.Where(f => f.Kind != ManualKind.Opening)) AddManual(f);
        return [.. output.OrderBy(l => l.Date)];

        void AddManual(ManualEntry f)
        {
            foreach (var l in f.Lines) output.Add(new(f.Date, l.ToEntry(), $"Fiş · {f.Description}", ManualId: f.Id, Kind: f.Kind));
        }
    }

    /// <summary>Hesap koduna göre sıralı mizan.</summary>
    public static IReadOnlyList<TrialRow> TrialBalance(IEnumerable<JournalLine> lines)
    {
        ArgumentNullException.ThrowIfNull(lines);
        var rows = new Dictionary<string, TrialRow>(StringComparer.Ordinal);
        foreach (var l in lines)
        {
            if (!rows.TryGetValue(l.Entry.Account, out var r)) rows[l.Entry.Account] = r = new TrialRow(l.Entry.Account);
            r.Debit = Money.R2(r.Debit + l.Entry.Debit);
            r.Credit = Money.R2(r.Credit + l.Entry.Credit);
        }
        return [.. rows.Values.OrderBy(r => r.Account, StringComparer.Ordinal)];
    }

    /// <summary>Hesap ekstresi (büyük defter, muavin): yürüyen bakiyeyle.</summary>
    public static IReadOnlyList<(JournalLine Line, decimal Balance)> LedgerOf(IEnumerable<JournalLine> lines, string account)
    {
        ArgumentNullException.ThrowIfNull(lines);
        var balance = 0m;
        var output = new List<(JournalLine, decimal)>();
        foreach (var l in lines.Where(l => l.Entry.Account == account))
        {
            balance = Money.R2(balance + l.Entry.Debit - l.Entry.Credit);
            output.Add((l, balance));
        }
        return output;
    }

    /// <summary>Basit gelir tablosu. Satılan malın maliyeti dönem sonu stok sayımıyla bulunur; burada yok.</summary>
    public static IncomeStatement Income(IReadOnlyCollection<TrialRow> rows)
    {
        ArgumentNullException.ThrowIfNull(rows);
        decimal Sum(Func<string, bool> f, bool credit = false) =>
            Money.R2(rows.Where(r => f(r.Account)).Sum(r => credit ? -r.Balance : r.Balance));
        var sales = Sum(a => a.StartsWith('6') && !a.StartsWith("68", StringComparison.Ordinal) && !a.StartsWith("69", StringComparison.Ordinal), credit: true);
        var expenses = Sum(a => a.StartsWith('7'));
        var kkeg = Sum(a => a == "689" || a.StartsWith('9'));
        var profit = Money.R2(sales - expenses - kkeg);
        return new(sales, expenses, kkeg, profit, Money.R2(profit + kkeg));
    }

    /// <summary>Bilanço grupları (hesap planının ilk hanesi) ve dönem sonucu.</summary>
    public static BalanceSheet Balance(IReadOnlyCollection<TrialRow> rows)
    {
        ArgumentNullException.ThrowIfNull(rows);
        var groups = BalanceGroups.Keys.ToDictionary(g => g, _ => 0m, StringComparer.Ordinal);
        var result = 0m;
        foreach (var r in rows)
        {
            var g = r.Account[..1];
            if (g is "1" or "2") groups[g] = Money.R2(groups[g] + r.Balance);
            else if (g is "3" or "4" or "5") groups[g] = Money.R2(groups[g] - r.Balance);
            else result = Money.R2(result - r.Balance);
        }
        var assets = Money.R2(groups["1"] + groups["2"]);
        var liabilities = Money.R2(groups["3"] + groups["4"] + groups["5"] + result);
        return new(groups, assets, liabilities, result);
    }

    /// <summary>İşletme / serbest meslek defteri: ay ay gelir ve gider (KDV hariç).</summary>
    public static IReadOnlyList<BookMonth> BookSummary(IReadOnlyCollection<Document> docs, int year)
    {
        ArgumentNullException.ThrowIfNull(docs);
        return [.. Enumerable.Range(1, 12).Select(m => new BookMonth(m,
            Money.R2(docs.Where(d => d.Status.Booked() && d.IsSale && d.Day.Year == year && d.Day.Month == m).Sum(d => d.BaseTotal)),
            Money.R2(docs.Where(d => d.Status.Booked() && !d.IsSale && d.Day.Year == year && d.Day.Month == m).Sum(d => d.BaseTotal))))];
    }

    /// <summary>
    /// İlk belgeden <paramref name="untilYear"/>/<paramref name="untilMonth"/> ayına kadar ay ay KDV; devreden KDV bir
    /// sonraki aya taşınır. <paramref name="pending"/> true ise onay bekleyenler de tahmin olarak katılır.
    /// </summary>
    public static IReadOnlyList<VatMonth> VatMonths(IEnumerable<Document> docs, int untilYear, int untilMonth, bool pending = false)
    {
        ArgumentNullException.ThrowIfNull(docs);
        var used = docs.Where(d => d.Status.Booked() || (pending && d.Status != DocStatus.Rejected)).ToList();
        if (used.Count == 0) return [new VatMonth(untilYear, untilMonth)];
        var first = used.Min(d => d.Day);
        var until = new DateOnly(untilYear, untilMonth, 1);
        // Belgeler bir kez aya göre gruplanır: çok eski tarihli tek belge uzun ay döngüsü açsa da her ay belge taranmaz.
        var byMonth = used.ToLookup(d => (d.Day.Year, d.Day.Month));
        var output = new List<VatMonth>();
        var carry = 0m;
        for (var t = new DateOnly(first.Year, first.Month, 1); t <= until; t = t.AddMonths(1))
        {
            var m = new VatMonth(t.Year, t.Month) { CarryIn = carry };
            foreach (var d in byMonth[(t.Year, t.Month)])
            {
                if (d.IsSale)
                {
                    foreach (var l in d.Lines)
                    {
                        var c = m.Rates.GetValueOrDefault(l.Rate, new VatAmount(0, 0));
                        m.Rates[l.Rate] = new VatAmount(Money.R2(c.Base + l.Base), Money.R2(c.Vat + l.Vat));
                    }
                }
                else
                {
                    m.Deductible = Money.R2(m.Deductible + d.VatTotal);
                }
            }
            carry = m.CarryOut;
            output.Add(m);
        }
        return output;
    }

    /// <summary>Aynı kişiyle ayda KDV hariç sınır ve üstü işlemler.</summary>
    public static IReadOnlyList<BabsRow> Babs(IEnumerable<Document> docs, int year, int month)
    {
        ArgumentNullException.ThrowIfNull(docs);
        var limit = TaxRules.ForYear(year).BabsLimit;
        var rows = new Dictionary<string, BabsRow>(StringComparer.Ordinal);
        foreach (var d in docs)
        {
            var id = d.PartyTaxId;
            if (d.Status is DocStatus.Rejected or DocStatus.Draft) continue;
            if (d.Day.Year != year || d.Day.Month != month || id is null || !TaxId.IsValid(id) || TaxId.IsPlaceholder(id)) continue;
            var key = $"{d.IsSale}:{id}";
            if (!rows.TryGetValue(key, out var r)) rows[key] = r = new BabsRow(d.IsSale, id, d.Title);
            r.Count++;
            r.Base = Money.R2(r.Base + d.BaseTotal);
        }
        return [.. rows.Values.Where(r => r.Base >= limit).OrderByDescending(r => r.Base)];
    }
}
