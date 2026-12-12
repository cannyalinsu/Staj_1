using Mizan.Domain.Books;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Tests;

// Yıl sonu (yansıtma, 690, 590/591 devri, kapanış/açılış) ve kur değerlemesi (646/656).
public class YearEndTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 12, 9, 0, 0, TimeSpan.Zero);
    private static readonly DateOnly Day = new(2026, 6, 1);

    /// <summary>Çift taraflı kayıtlardan mizan: (borç hesabı, alacak hesabı, tutar).</summary>
    private static List<TrialRow> Trial(params (string Debit, string Credit, decimal Amount)[] moves) =>
        [.. Ledger.TrialBalance(moves.SelectMany(m => new[]
        {
            new JournalLine(Day, new Entry(m.Debit, Debit: m.Amount), "test"),
            new JournalLine(Day, new Entry(m.Credit, Credit: m.Amount), "test"),
        }))];

    /// <summary>Fişleri mizana uygular: hesap → bakiye (borç artı).</summary>
    private static Dictionary<string, decimal> Apply(IEnumerable<TrialRow> rows, IEnumerable<YearEndEntry> entries)
    {
        var balances = rows.ToDictionary(r => r.Account, r => r.Balance, StringComparer.Ordinal);
        foreach (var l in entries.SelectMany(e => e.Lines))
            balances[l.Account] = balances.GetValueOrDefault(l.Account) + l.Debit - l.Credit;
        return balances.Where(b => b.Value != 0).ToDictionary(StringComparer.Ordinal);
    }

    private static string Line(ManualLine l) => l.Debit > 0 ? $"{l.Account} B {l.Debit:0.##}" : $"{l.Account} A {l.Credit:0.##}";

    private static readonly (string, string, decimal)[] ProfitYear =
    [
        ("100", "500", 50_000m),     // sermaye
        ("153", "320", 30_000m),     // mal alımı
        ("120", "600", 60_000m),     // satış
        ("770", "100", 8_000m),
        ("770.01", "102", 2_000m),
        ("760", "100", 1_000m),
        ("780", "102", 500m),
        ("689", "100", 300m),        // KKEG
    ];

    [Fact]
    public void KarliYilYansitmaSmmVergiVeDevir()
    {
        var rows = Trial(ProfitYear);
        var plan = YearEnd.Plan(2026, rows, new YearEndOptions(EndingStock: 10_000m, Tax: 6_000m));

        Assert.Equal([ManualKind.YearEnd, ManualKind.YearEnd, ManualKind.YearEnd, ManualKind.Closing, ManualKind.Opening],
            plan.Entries.Select(e => e.Kind));
        Assert.Equal([new DateOnly(2026, 12, 31), new DateOnly(2026, 12, 31), new DateOnly(2026, 12, 31), new DateOnly(2026, 12, 31),
            new DateOnly(2027, 1, 1)], plan.Entries.Select(e => e.Date));
        Assert.Equal((28_200m, 6_000m, 22_200m), (plan.PreTax, plan.Tax, plan.Net));

        // SMM = 153 bakiyesi − sayım; 7xx yansıtma hesabından geçerek 6xx'e.
        Assert.Equal(
        [
            "621 B 20000", "153 A 20000",
            "631 B 1000", "761 A 1000", "761 B 1000", "760 A 1000",
            "632 B 10000", "771 A 10000", "771 B 10000", "770 A 8000", "770.01 A 2000",
            "660 B 500", "781 A 500", "781 B 500", "780 A 500",
        ], plan.Entries[0].Lines.Select(Line));

        // Gelirler 690'ın alacağına, giderler borcuna.
        Assert.Equal(
            ["600 B 60000", "690 A 60000", "690 B 31800", "621 A 20000", "631 A 1000", "632 A 10000", "660 A 500", "689 A 300"],
            plan.Entries[1].Lines.Select(Line));

        Assert.Equal(["691 B 6000", "370 A 6000", "690 B 28200", "691 A 6000", "692 A 22200", "692 B 22200", "590 A 22200"],
            plan.Entries[2].Lines.Select(Line));

        // Kapanıştan sonra bütün hesaplar sıfır; açılış bilanço hesaplarını geri getirir.
        Assert.Empty(Apply(rows, plan.Entries.Take(4)));
        var opening = Apply([], [plan.Entries[4]]);
        Assert.Equal(new Dictionary<string, decimal>(StringComparer.Ordinal)
        {
            ["100"] = 40_700m, ["102"] = -2_500m, ["120"] = 60_000m, ["153"] = 10_000m,
            ["320"] = -30_000m, ["370"] = -6_000m, ["500"] = -50_000m, ["590"] = -22_200m,
        }, opening);
        Assert.Equal(["100 B 40700", "120 B 60000", "153 B 10000"], plan.Entries[4].Lines.Take(3).Select(Line));

        // Her fiş kurala uyar (borç = alacak) ve dönem sonu fişi olarak kaydedilebilir.
        foreach (var e in plan.Entries)
            Assert.Equal(e.Kind, ManualEntry.CreateSystem(e.Kind, Guid.NewGuid(), e.Date, e.Description, e.Lines, Guid.NewGuid(), Now).Kind);
    }

    [Fact]
    public void ZararliYil591eDevreder()
    {
        var rows = Trial(("100", "500", 10_000m), ("100", "600", 1_000m), ("770", "100", 3_000m));
        var plan = YearEnd.Plan(2026, rows);

        Assert.Equal((-2_000m, 0m, -2_000m), (plan.PreTax, plan.Tax, plan.Net));
        Assert.Equal(["690 A 2000", "692 B 2000", "692 A 2000", "591 B 2000"], plan.Entries[2].Lines.Select(Line));
        Assert.Equal(new Dictionary<string, decimal>(StringComparer.Ordinal) { ["100"] = 8_000m, ["500"] = -10_000m, ["591"] = 2_000m },
            Apply([], [plan.Entries[^1]]));
        Assert.Empty(Apply(rows, plan.Entries.Where(e => e.Kind != ManualKind.Opening)));
    }

    [Fact]
    public void YalnizBilancoHesabiVarsaKapanisVeAcilis()
    {
        var plan = YearEnd.Plan(2026, Trial(("100", "500", 5_000m)));
        Assert.Equal([ManualKind.Closing, ManualKind.Opening], plan.Entries.Select(e => e.Kind));
        Assert.Equal(["500 B 5000", "100 A 5000"], plan.Entries[0].Lines.Select(Line));
        Assert.Equal(["100 B 5000", "500 A 5000"], plan.Entries[1].Lines.Select(Line));
    }

    [Fact]
    public void GecersizGirdiReddedilir()
    {
        Assert.Contains("bakiye yok", Assert.Throws<DomainException>(() => YearEnd.Plan(2026, [])).Message, StringComparison.Ordinal);
        Assert.Contains("bakiye yok", Assert.Throws<DomainException>(() => YearEnd.Plan(2026, Trial(("100", "100", 5m)))).Message,
            StringComparison.Ordinal);
        var rows = Trial(ProfitYear);
        Assert.Contains("büyük olamaz", Assert.Throws<DomainException>(() =>
            YearEnd.Plan(2026, rows, new YearEndOptions(EndingStock: 30_000.01m))).Message, StringComparison.Ordinal);
        Assert.Throws<DomainException>(() => YearEnd.Plan(2026, rows, new YearEndOptions(Tax: -1m)));
        Assert.Throws<DomainException>(() => YearEnd.Plan(2026, rows, new YearEndOptions(Tax: 1.005m)));
        Assert.Throws<DomainException>(() => YearEnd.Plan(2100, rows));
        Assert.Contains("alt hesaplı", Assert.Throws<DomainException>(() =>
            YearEnd.Plan(2026, Trial(("153.01", "320", 100m)), new YearEndOptions(EndingStock: 50m))).Message, StringComparison.Ordinal);
    }

    [Fact]
    public void DefterAcilisiGununBasinaKoyarKapanisiIsaretler()
    {
        var company = Mizan.Domain.Companies.Company.Create(null, "Firma", "1234567890", Mizan.Domain.Companies.BookType.Balance, Now);
        var user = Guid.NewGuid();
        var plan = YearEnd.Plan(2026, Trial(("100", "500", 5_000m)));
        var manual = new List<ManualEntry>
        {
            ManualEntry.Create(company.Id, new DateOnly(2026, 6, 1), "Sermaye", [new("100", 5_000, 0, ""), new("500", 0, 5_000, "")], user, Now),
            ManualEntry.Create(company.Id, new DateOnly(2027, 1, 1), "Kasa sayımı", [new("100", 10, 0, ""), new("102", 0, 10, "")], user, Now),
        };
        manual.AddRange(plan.Entries.Select(e => ManualEntry.CreateSystem(e.Kind, company.Id, e.Date, e.Description, e.Lines, user, Now)));

        var lines = Ledger.Journal([], [], company, new PostingConfig(), new DateOnly(2026, 1, 1), new DateOnly(2027, 12, 31), manual: manual);
        var jan = lines.Where(l => l.Date.Year == 2027).ToList();
        Assert.Equal([ManualKind.Opening, ManualKind.Opening, ManualKind.Manual, ManualKind.Manual], jan.Select(l => l.Kind));
        Assert.Equal([false, false, true, true], lines.Where(l => l.Date.Year == 2026).Select(l => l.IsClosing));
        Assert.False(jan[0].IsClosing);

        // Kapanış dahil mizan boş; kapanış hariç mizan bakiyeleri gösterir.
        var year = lines.Where(l => l.Date.Year == 2026).ToList();
        Assert.Empty(YearEnd.Open(Ledger.TrialBalance(year)));
        Assert.Equal([5_000m, -5_000m], Ledger.TrialBalance(year.Where(l => !l.IsClosing)).Select(r => r.Balance));
    }

    [Fact]
    public void DonemSonuFisiTekTekDegismez()
    {
        var e = ManualEntry.CreateSystem(ManualKind.Closing, Guid.NewGuid(), new DateOnly(2026, 12, 31), "Kapanış",
            [new("500", 5, 0, ""), new("100", 0, 5, "")], Guid.NewGuid(), Now);
        Assert.Throws<DomainException>(() => e.Update(e.Date, "x", [new("500", 6, 0, ""), new("100", 0, 6, "")], Now));
        Assert.Throws<ArgumentOutOfRangeException>(() => ManualEntry.CreateSystem(ManualKind.Manual, Guid.NewGuid(), e.Date, "x",
            e.Lines, Guid.NewGuid(), Now));
    }

    // ---- Kur değerlemesi ----

    private static readonly Dictionary<string, decimal> Books = new(StringComparer.Ordinal)
    {
        ["102.02"] = 340_000m,     // 10.000 USD, 34,00'dan
        ["320.05"] = -175_000m,    // 5.000 EUR borç, 35,00'dan
        ["102.03"] = 100_000m,
    };

    [Fact]
    public void VarlikKurArtisi646BorcKurArtisi656()
    {
        var lines = Revaluation.Lines(
        [
            new FxItem("102.02", "usd", 10_000m, 35.1234m),
            new FxItem("320.05", "EUR", 5_000m, 36.5m),
            new FxItem("102.03", "GBP", 2_000m, 50m),   // değişmedi: satır yok
        ], Books);

        Assert.Equal(["102.02 B 11234", "646 A 11234", "656 B 7500", "320.05 A 7500"], lines.Select(Line));
        Assert.Equal("USD 10.000,00 × 35,1234", lines[0].Note);
        Assert.Equal("320.05 kur farkı", lines[2].Note);
    }

    [Fact]
    public void KurDususuTersYonde()
    {
        var lines = Revaluation.Lines([new FxItem("102.02", "USD", 10_000m, 33m), new FxItem("320.05", "EUR", 5_000m, 34m)], Books);
        Assert.Equal(["656 B 10000", "102.02 A 10000", "320.05 B 5000", "646 A 5000"], lines.Select(Line));
    }

    [Theory]
    [InlineData("600", "USD", 1, 1, "varlık ya da borç")]
    [InlineData("102.02", "US", 1, 1, "üç harf")]
    [InlineData("102.02", "TRY", 1, 1, "TL hesabı")]
    [InlineData("102.02", "USD", 0, 1, "döviz tutarı")]
    [InlineData("102.02", "USD", 1.001, 1, "döviz tutarı")]
    [InlineData("102.02", "USD", 1, 0, "kur")]
    [InlineData("102.02", "USD", 1, 1.0000001, "kur")]
    public void GecersizKurSatiriReddedilir(string account, string currency, decimal amount, decimal rate, string message)
    {
        var ex = Assert.Throws<DomainException>(() => Revaluation.Lines([new FxItem(account, currency, amount, rate)], Books));
        Assert.Contains(message, ex.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void AyniHesapIkiKezYaDaFarkYoksaReddedilir()
    {
        Assert.Contains("iki kez", Assert.Throws<DomainException>(() => Revaluation.Lines(
            [new FxItem("102.02", "USD", 1, 1), new FxItem("102.02", "USD", 2, 1)], Books)).Message, StringComparison.Ordinal);
        Assert.Contains("Kur farkı yok", Assert.Throws<DomainException>(() => Revaluation.Lines(
            [new FxItem("102.02", "USD", 10_000m, 34m)], Books)).Message, StringComparison.Ordinal);
        Assert.Throws<DomainException>(() => Revaluation.Lines([], Books));
    }
}
