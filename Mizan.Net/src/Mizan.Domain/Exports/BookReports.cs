using System.Globalization;
using Mizan.Domain.Books;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Exports;

/// <summary>
/// Defter ekranlarının indirilebilir tabloları (Excel/CSV): yevmiye, mizan, muavin, mali tablolar, işletme defteri özeti.
/// Ekranla aynı hesaptan gelir; tutar hücreleri sayıdır (Excel'de toplanabilir), metin hiçbir zaman formül olmaz.
/// </summary>
public static class BookReports
{
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    /// <summary>Yevmiye: aynı kaynağın (belge, fiş, yan kayıt) ardışık satırları bir madde.</summary>
    public static ExportTable Journal(IEnumerable<JournalLine> lines)
    {
        ArgumentNullException.ThrowIfNull(lines);
        var rows = new List<IReadOnlyList<ExportCell>>();
        var item = 0;
        object? lastKey = null;
        decimal debit = 0, credit = 0;
        foreach (var l in lines)
        {
            object key = l.DocumentId is { } d ? d : l.ManualId is { } m ? m : (l.Date, l.Text);
            if (!key.Equals(lastKey)) item++;
            lastKey = key;
            rows.Add([Int(item), Date(l.Date), l.Entry.Account, l.Entry.Name(), Describe(l), Amount(l.Entry.Debit), Amount(l.Entry.Credit)]);
            debit += l.Entry.Debit;
            credit += l.Entry.Credit;
        }
        rows.Add(["", "", "", "", "Toplam", Amount(debit), Amount(credit)]);
        return new ExportTable(["Madde", "Tarih", "Hesap kodu", "Hesap adı", "Açıklama", "Borç", "Alacak"], rows);
    }

    /// <summary>Mizan: borç ve alacak toplamı, bakiye yönüne göre iki sütun.</summary>
    public static ExportTable Trial(IReadOnlyCollection<TrialRow> trial)
    {
        ArgumentNullException.ThrowIfNull(trial);
        var rows = trial.Select(r => (IReadOnlyList<ExportCell>)
        [
            r.Account, r.Name, Amount(r.Debit), Amount(r.Credit),
            Amount(r.Balance > 0 ? r.Balance : 0), Amount(r.Balance < 0 ? -r.Balance : 0),
        ]).ToList();
        rows.Add(["", "Toplam", Amount(trial.Sum(r => r.Debit)), Amount(trial.Sum(r => r.Credit)),
            Amount(trial.Sum(r => r.Balance > 0 ? r.Balance : 0)), Amount(trial.Sum(r => r.Balance < 0 ? -r.Balance : 0))]);
        return new ExportTable(["Hesap kodu", "Hesap adı", "Borç", "Alacak", "Borç bakiyesi", "Alacak bakiyesi"], rows);
    }

    /// <summary>Muavin (hesap ekstresi): yürüyen bakiye ve yönü.</summary>
    public static ExportTable Ledger(string account, IEnumerable<(JournalLine Line, decimal Balance)> lines)
    {
        ArgumentNullException.ThrowIfNull(lines);
        var rows = lines.Select(x => (IReadOnlyList<ExportCell>)
        [
            Date(x.Line.Date), Describe(x.Line), Amount(x.Line.Entry.Debit), Amount(x.Line.Entry.Credit),
            Amount(Math.Abs(x.Balance)), x.Balance == 0 ? "" : x.Balance > 0 ? "B" : "A",
        ]).ToList();
        return new ExportTable([$"Tarih ({account} {Posting.NameOf(account)})", "Açıklama", "Borç", "Alacak", "Bakiye", "B/A"], rows);
    }

    /// <summary>Bilanço esaslı firmanın özet gelir tablosu ve bilançosu tek sayfada.</summary>
    public static ExportTable Statements(IncomeStatement income, BalanceSheet sheet)
    {
        ArgumentNullException.ThrowIfNull(income);
        ArgumentNullException.ThrowIfNull(sheet);
        var rows = new List<IReadOnlyList<ExportCell>>
        {
            new ExportCell[] { "Gelir tablosu (özet)", "" },
            new[] { "Satışlar", Amount(income.Sales) },
            new[] { "Giderler", Amount(income.Expenses) },
            new[] { "KKEG", Amount(income.Kkeg) },
            new[] { "Dönem sonucu", Amount(income.Profit) },
            new[] { "Mali kâr (KKEG eklenmiş)", Amount(income.Taxable) },
            new ExportCell[] { "", "" },
            new ExportCell[] { "Bilanço (özet)", "" },
        };
        foreach (var (group, name) in Books.Ledger.BalanceGroups) rows.Add([$"{group} · {name}", Amount(sheet.Groups[group])]);
        rows.Add(["Dönem sonucu", Amount(sheet.Result)]);
        rows.Add(["Aktif toplamı", Amount(sheet.Assets)]);
        rows.Add(["Pasif toplamı", Amount(sheet.Liabilities)]);
        return new ExportTable(["Kalem", "Tutar"], rows);
    }

    /// <summary>İşletme ya da serbest meslek kazanç defteri: ay ay gelir, gider, fark.</summary>
    public static ExportTable BookSummary(IReadOnlyCollection<BookMonth> months)
    {
        ArgumentNullException.ThrowIfNull(months);
        var rows = months.Select(m => (IReadOnlyList<ExportCell>)
            [TaxCalendar.MonthNames[m.Month - 1], Amount(m.Income), Amount(m.Expense), Amount(m.Income - m.Expense)]).ToList();
        rows.Add(["Toplam", Amount(months.Sum(m => m.Income)), Amount(months.Sum(m => m.Expense)), Amount(months.Sum(m => m.Income - m.Expense))]);
        return new ExportTable(["Ay", "Gelir (KDV hariç)", "Gider (KDV hariç)", "Fark"], rows);
    }

    /// <summary>Elle fişler: fiş başına satırlar (fiş no, tarih, tür, açıklama, hesap, borç, alacak).</summary>
    public static ExportTable ManualEntries(IEnumerable<ManualEntry> entries)
    {
        ArgumentNullException.ThrowIfNull(entries);
        var rows = new List<IReadOnlyList<ExportCell>>();
        var no = 0;
        foreach (var e in entries.OrderBy(e => e.Date).ThenBy(e => e.Kind == ManualKind.Opening ? 0 : 1))
        {
            no++;
            foreach (var l in e.Lines)
            {
                rows.Add([Int(no), Date(e.Date), e.Description, l.Account, Posting.NameOf(l.Account), l.Note ?? "", Amount(l.Debit), Amount(l.Credit)]);
            }
        }
        return new ExportTable(["Fiş", "Tarih", "Açıklama", "Hesap kodu", "Hesap adı", "Satır açıklaması", "Borç", "Alacak"], rows);
    }

    private static string Describe(JournalLine l) => string.IsNullOrEmpty(l.Entry.Note) ? l.Text : $"{l.Text} · {l.Entry.Note}";

    private static string Name(this Entry e) => Posting.NameOf(e.Account);

    private static ExportCell Date(DateOnly d) => d.ToString("dd.MM.yyyy", CultureInfo.InvariantCulture);

    private static ExportCell Int(int n) => new(n.ToString(CultureInfo.InvariantCulture), n);

    /// <summary>Tutar: metin Türkçe "1234,56", Excel'de sayı. Sıfır boş hücre değil 0,00 (toplamda boşluk olmasın).</summary>
    private static ExportCell Amount(decimal d)
    {
        var v = Money.R2(d);
        return new ExportCell(v.ToString("0.00", Tr), v);
    }
}
