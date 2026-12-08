using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;

namespace Mizan.Domain.Tests;

// Defterler, bordro, cari, beyanname, takvim ve hatırlatmalar. Örnekler Flutter test/domain_test.dart,
// oracle_test.dart (dış kaynakların çözülmüş örnekleri), reminders_test.dart ve scenarios_test.dart'tan:
// iki sürüm aynı sonucu vermeli.
public class BooksTests
{
    private static readonly DateTimeOffset Now = new(2026, 1, 1, 9, 0, 0, TimeSpan.FromHours(3));
    private static readonly Guid Advisor = Guid.NewGuid();
    private static readonly Company Company = CompanyWithCar("Yılmaz Gıda", "1234567890");

    private static Company CompanyWithCar(string name, string taxId)
    {
        var c = Company.Create(null, name, taxId, BookType.Balance, Now);
        c.Update(name, taxId, BookType.Balance, hasCar: true, null, null);
        return c;
    }

    private static Document Doc(Direction direction, DateOnly date, IReadOnlyList<VatLine> lines, DocStatus status = DocStatus.Approved,
        Payment payment = Payment.Credit, DocType type = DocType.EInvoice, Category category = Category.Goods,
        string? taxId = "1234567890", string? party = null, string? number = null, Guid? companyId = null)
    {
        var d = Document.Create(companyId ?? Guid.Empty, Guid.NewGuid(), DocSource.Manual,
            new DocumentData(direction, type, party, taxId, null, number, null, null, date, lines,
                Money.R2(lines.Sum(l => l.Base + l.Vat)), payment, category),
            date.Year < 2000 ? Now : new DateTimeOffset(date.ToDateTime(new TimeOnly(9, 0)), TimeSpan.FromHours(3)));
        switch (status)
        {
            case DocStatus.Sent: d.Submit(); break;
            case DocStatus.Approved: d.Submit(); d.Approve(Advisor, Now); break;
            case DocStatus.Exported: d.Submit(); d.Approve(Advisor, Now); d.MarkExported(); break;
            case DocStatus.Question: d.Submit(); d.Ask(Advisor, "Not", Now); break;
            case DocStatus.Rejected: d.Submit(); d.Reject(Advisor, "Ret", Now); break;
        }
        return d;
    }

    private static VatLine Line(decimal @base, int rate = 20) => new(rate, @base, Money.R2(@base * rate / 100));

    private static Document Sale(decimal @base = 1000, int month = 11, Payment pay = Payment.Credit) =>
        Doc(Direction.Sale, new DateOnly(2026, month, 10), [Line(@base)], payment: pay);

    private static Document Buy(decimal @base = 2500, int month = 11, DocStatus status = DocStatus.Approved) =>
        Doc(Direction.Purchase, new DateOnly(2026, month, 5), [Line(@base)], status);

    private static EmployeeEntry Emp(decimal gross, DateOnly? start = null, Incentive incentive = Incentive.Standard) =>
        new(Guid.NewGuid(), "Ali Kaya", "", "", gross, start ?? new DateOnly(2025, 6, 1), null, incentive);

    private static Payslip Jan(decimal gross, Incentive incentive = Incentive.None) =>
        Payroll.Slip(Emp(gross, new DateOnly(2026, 1, 1), incentive), 2026, 1)!;

    // --- satış ve raporlar (domain_test) ---

    [Fact]
    public void KdvDevredenAyaTasinir()
    {
        var m = Ledger.VatMonths([Sale(), Buy(), Sale(2000, month: 12)], 2026, 12);
        Assert.Equal(300, m[0].CarryOut);
        Assert.Equal(300, m[^1].CarryIn);
        Assert.Equal(100, m[^1].Payable);
    }

    [Fact]
    public void MizanBorcVeAlacakEsit()
    {
        var lines = Ledger.Journal([Sale(), Buy()], [], Company, new PostingConfig(), new DateOnly(2026, 1, 1), new DateOnly(2026, 12, 31));
        var rows = Ledger.TrialBalance(lines);
        Assert.Equal(rows.Sum(r => r.Debit), rows.Sum(r => r.Credit));
        Assert.Equal(-1000, rows.Single(r => r.Account == "600").Balance);
    }

    [Fact]
    public void BaSiniriVeTaslakHaric()
    {
        var rows = Ledger.Babs([Buy(3000), Buy(3000.5m), Buy(9000, status: DocStatus.Draft)], 2026, 11);
        var row = Assert.Single(rows);
        Assert.Equal(2, row.Count);
        Assert.False(row.Sale);
        Assert.Equal(6000.5m, row.Base);
    }

    [Fact]
    public void AmortismanPlani()
    {
        var a = new AssetEntry(Guid.NewGuid(), "Makine", 10000, new DateOnly(2026, 3, 1), 5, DepreciationMethod.Declining);
        Assert.Equal([4000m, 2400m, 1440m, 864m, 1296m], a.Schedule().Select(s => s.Amount));
        Assert.Equal(6400, a.Accumulated(2027));

        var e = Depreciation.Entries(a, 2027);
        Assert.Equal(["770 2400 0", "257 0 2400"], e.Select(x => $"{x.Account} {x.Debit:0.##} {x.Credit:0.##}"));
    }

    [Fact]
    public void GecersizOmurdePlanCikmaz()
    {
        Assert.Empty(new AssetEntry(Guid.NewGuid(), "A", 1000, new DateOnly(2026, 1, 1), 0, DepreciationMethod.Straight).Schedule());
        Assert.Empty(new AssetEntry(Guid.NewGuid(), "A", 1000, new DateOnly(2026, 1, 1), 1_000_000, DepreciationMethod.Straight).Schedule());
        var straight = new AssetEntry(Guid.NewGuid(), "A", 1000, new DateOnly(2026, 1, 1), 3, DepreciationMethod.Straight);
        Assert.Equal([333.33m, 333.33m, 333.34m], straight.Schedule().Select(s => s.Amount));
    }

    [Fact]
    public void TakvimHaftaSonunuPazartesiyeKaydirir()
    {
        var list = TaxCalendar.Deadlines(new DateOnly(2026, 12, 6), BookType.Balance, days: 40);
        Assert.Equal(new DateOnly(2026, 12, 28), list.First(d => d.Title.StartsWith("KDV", StringComparison.Ordinal)).Date);
        Assert.Equal(new DateOnly(2026, 12, 28), list.First(d => d.Title.StartsWith("Muhtasar", StringComparison.Ordinal)).Date);
    }

    [Fact]
    public void SerbestMeslekDefterindeBaBsYokYillikBeyanMartSonu()
    {
        var list = TaxCalendar.Deadlines(new DateOnly(2027, 1, 1), BookType.Freelance, days: 120);
        Assert.DoesNotContain(list, d => d.Title == "Form Ba-Bs");
        Assert.Contains(list, d => d.Title == "Yıllık gelir vergisi" && d.Date == new DateOnly(2027, 3, 31));
    }

    // --- bordro (domain_test, oracle_test) ---

    [Theory]
    [InlineData(1)]
    [InlineData(7)]
    [InlineData(12)]
    public void AsgariUcretliNetVeVergiYok(int month)
    {
        var s = Payroll.Slip(Emp(33030), 2026, month)!;
        Assert.Equal(28075.50m, s.Net);
        Assert.Equal(0, s.IncomeTax);
        Assert.Equal(0, s.Stamp);
    }

    [Fact]
    public void AsgariUcretKesintileriVeIsverenMaliyeti()
    {
        var s = Jan(33030);
        Assert.Equal(4624.20m, s.EmployeeSgk);
        Assert.Equal(330.30m, s.EmployeeUnemployment);
        Assert.Equal(7184.03m, s.EmployerSgk);
        Assert.Equal(660.60m, s.EmployerUnemployment);
        Assert.Equal(40874.63m, s.Cost);
        Assert.Equal(40214.03m, Jan(33030, Incentive.Standard).Cost);
        Assert.Equal(39223.13m, Jan(33030, Incentive.Manufacturing).Cost);
    }

    [Fact]
    public void ElliBinBrutOcak()
    {
        var s = Jan(50000);
        Assert.Equal(7000, s.EmployeeSgk);
        Assert.Equal(500, s.EmployeeUnemployment);
        Assert.Equal(2163.67m, s.IncomeTax);
        Assert.Equal(128.80m, s.Stamp);
        Assert.Equal(40207.53m, s.Net);
    }

    [Fact]
    public void KirkBinBrutOcakGelirVergisi() => Assert.Equal(888.67m, Jan(40000).IncomeTax);

    [Fact]
    public void SgkTavaniUstuPrimeGirmez()
    {
        Assert.Equal(297270, Jan(400000).SgkBase);
        Assert.Equal(41617.80m, Jan(400000).EmployeeSgk);
    }

    [Fact]
    public void AyOrtasiGirisGunOrantili()
    {
        var e = Emp(33030, new DateOnly(2026, 12, 16));
        Assert.Equal(16, Payroll.Slip(e, 2026, 12)!.Days);
        Assert.Null(Payroll.Slip(e, 2026, 11));
    }

    [Fact]
    public void BordroKaydiDenk()
    {
        var e = Payroll.Entries(Payroll.Of([Emp(33030), Emp(61234.56m)], 2026, 12));
        Assert.Equal(e.Sum(x => x.Debit), e.Sum(x => x.Credit));
        Assert.Equal(["770", "335", "360", "361"], e.Select(x => x.Account));
    }

    // --- KDV (oracle_test) ---

    private static Document VatDoc(Direction dir, DateOnly at, decimal vat) =>
        Doc(dir, at, [new VatLine(20, vat * 5, vat)], payment: Payment.Bank);

    [Fact]
    public void DevredenIndirilecekHesaplananOdenecek()
    {
        var docs = new[]
        {
            VatDoc(Direction.Purchase, new DateOnly(2026, 2, 10), 20000),
            VatDoc(Direction.Purchase, new DateOnly(2026, 3, 10), 10000),
            VatDoc(Direction.Sale, new DateOnly(2026, 3, 20), 60000),
        };
        var m = Ledger.VatMonths(docs, 2026, 3)[^1];
        Assert.Equal(20000, m.CarryIn);
        Assert.Equal(10000, m.Deductible);
        Assert.Equal(60000, m.CalculatedTotal);
        Assert.Equal(30000, m.Payable);
    }

    [Fact]
    public void IndirilecekFazlasiSonrakiAyaDevreder()
    {
        var docs = new[] { VatDoc(Direction.Purchase, new DateOnly(2026, 3, 5), 700000), VatDoc(Direction.Sale, new DateOnly(2026, 3, 6), 600000) };
        var m = Ledger.VatMonths(docs, 2026, 3)[^1];
        Assert.Equal(0, m.Payable);
        Assert.Equal(100000, m.CarryOut);
    }

    [Fact]
    public void CokEskiTarihliBelgeDevriBozmaz()
    {
        // 2. yıl tarihli belge ~24.300 aylık döngü açar; belgeler aya göre gruplandığı için her ayda yeniden taranmaz.
        var docs = new List<Document> { VatDoc(Direction.Purchase, new DateOnly(2, 1, 1), 500) };
        for (var i = 0; i < 2000; i++) docs.Add(VatDoc(Direction.Sale, new DateOnly(2026, 3, 1 + i % 28), 1));
        var months = Ledger.VatMonths(docs, 2026, 3);
        Assert.Equal((2026 - 2) * 12 + 3, months.Count);
        var m = months[^1];
        Assert.Equal(500, m.CarryIn);
        Assert.Equal(2000, m.CalculatedTotal);
        Assert.Equal(1500, m.Payable);
    }

    // --- cari ve beyanname (domain_test) ---

    private static Document ArchiveSale(DocStatus status) =>
        Doc(Direction.Sale, new DateOnly(2026, 12, 1), [new VatLine(10, 1000, 100)], status, type: DocType.EArchive,
            taxId: "10000000146", party: "Ayşe Demir", number: "MZN2026000000001");

    private static MoveEntry Cheque(PaperStatus status = PaperStatus.Open, DateOnly? settledAt = null) =>
        new(Guid.NewGuid(), MoveKind.Collection, MoveMethod.Cheque, "Ayşe Demir", "10000000146", new DateOnly(2026, 12, 3), 1000,
            new DateOnly(2027, 1, 15), "", status, settledAt, "");

    [Fact]
    public void VadeliSatisVeCekleTahsilatBakiyesi()
    {
        var a = Assert.Single(Cari.Accounts([ArchiveSale(DocStatus.Sent)], [Cheque()], Company));
        Assert.Equal(100, a.Balance);
        Assert.Equal("Satış MZN2026000000001", a.Lines[0].Text);
        Assert.Equal(1100, Assert.Single(Cari.Accounts([ArchiveSale(DocStatus.Sent)], [Cheque(PaperStatus.Bounced)], Company)).Balance);
        Assert.Empty(Cari.Accounts([ArchiveSale(DocStatus.Draft)], [], Company));
    }

    [Fact]
    public void TahsilEdilenCekIkiKayit()
    {
        var e = Cari.MoveEntries(Cheque(PaperStatus.Settled, new DateOnly(2027, 1, 15)));
        Assert.Equal(2, e.Count);
        Assert.Equal(["102", "101"], e[^1].Entries.Select(x => x.Account));
        var bounced = Cari.MoveEntries(Cheque(PaperStatus.Bounced, new DateOnly(2027, 1, 15)));
        Assert.Equal("Karşılıksız çek", bounced[^1].Entries[0].Note);
    }

    [Fact]
    public void Kdv1Taslagi()
    {
        var r = Returns.Kdv([ArchiveSale(DocStatus.Approved)], 2026, 12);
        Assert.Equal(100, r.Payable);
        Assert.Equal(new DateOnly(2027, 1, 28), r.Due);
        Assert.Equal("Aralık 2026", r.Period);
        Assert.Contains(r.Sections[0].Rows, x => x.Label == "Hesaplanan KDV %10" && x.Amount == 100);
        // Onay bekleyen yalnız istenirse sayılır.
        Assert.Equal(0, Returns.Kdv([ArchiveSale(DocStatus.Sent)], 2026, 12).Payable);
        Assert.Equal(100, Returns.Kdv([ArchiveSale(DocStatus.Sent)], 2026, 12, pending: true).Payable);
    }

    [Fact]
    public void MuhtasarTaslagiUcretStopajVeSgk()
    {
        var freelance = Doc(Direction.Purchase, new DateOnly(2026, 12, 4), [Line(10000)], payment: Payment.Bank,
            type: DocType.Freelance, category: Category.Service);
        var slips = Payroll.Of([Emp(50000, new DateOnly(2026, 1, 1), Incentive.None)], 2026, 12);
        var r = Returns.Muhtasar(slips, [freelance], Company, 2026, 12);

        Assert.Equal(new DateOnly(2027, 1, 26), r.Due);
        var rows = r.Sections.SelectMany(s => s.Rows).ToDictionary(x => x.Label);
        Assert.Equal(10000, rows["Serbest meslek ve kira · gayrisafi"].Amount);
        Assert.Equal(2000, rows["Kesilen vergi"].Amount);
        Assert.Equal(1, rows["Çalışan sayısı"].Count);
        Assert.Equal(30, rows["Prim günü toplamı"].Count);
        Assert.Equal(Money.R2(slips[0].IncomeTax + 2000 + slips[0].Stamp), r.Payable);
        Assert.Contains("Taslaktır", r.AsText("Yılmaz Gıda"), StringComparison.Ordinal);
    }

    // --- hatırlatmalar (reminders_test) ---

    private static ReminderCounts Counts(params (string Company, DocStatus Status)[] docs)
    {
        var ids = new Dictionary<string, Guid>();
        return ReminderCounts.Of(docs.Select(d =>
        {
            if (!ids.TryGetValue(d.Company, out var id)) ids[d.Company] = id = Guid.NewGuid();
            return Doc(Direction.Purchase, new DateOnly(2026, 12, 1), [Line(100)], d.Status, companyId: id);
        }));
    }

    private static readonly ReminderCounts Queue =
        Counts(("a", DocStatus.Sent), ("a", DocStatus.Sent), ("b", DocStatus.Sent), ("c", DocStatus.Approved));

    [Fact]
    public void MusavirKdvSonGunundenBesVeBirGunOnce()
    {
        // Kasım KDV'si 28 Aralık 2026 pazartesi.
        var r = Reminders.For(new DateTime(2026, 12, 20, 9, 0, 0), advisor: true, Queue);
        Assert.Equal(new DateTime(2026, 12, 23, 10, 0, 0), r[0].At);
        Assert.Equal("KDV beyanına 5 gün kaldı", r[0].Title);
        Assert.Equal("2 firmada 3 belge onay bekliyor.", r[0].Body);
        Assert.Equal(new DateTime(2026, 12, 27, 10, 0, 0), r[1].At);
        Assert.Equal("Yarın KDV beyanının son günü", r[1].Title);
        // Ocak'taki hatırlatma uzak: sayı eskiyeceği için genel cümle.
        var jan = r.First(x => x.At.Month == 1);
        Assert.Equal(new DateTime(2027, 1, 23, 10, 0, 0), jan.At);
        Assert.Equal("Aralık 2026 dönemi. Onay bekleyen belgeleri kontrol edin.", jan.Body);
    }

    [Fact]
    public void KuyrukBossaSoylerGecmisSaatAtlanir()
    {
        var r = Reminders.For(new DateTime(2026, 12, 23, 11, 0, 0), advisor: true, Counts(("c", DocStatus.Approved)));
        Assert.Equal(new DateTime(2026, 12, 27, 10, 0, 0), r[0].At);
        Assert.Equal("Kasım 2026 dönemi. Kuyrukta onay bekleyen belge yok.", r[0].Body);
    }

    [Fact]
    public void HaftaSonunaDusenSonGunPazartesiyeKayar()
    {
        // Şubat 2027 KDV'si 28 Mart pazar → 29 Mart pazartesi.
        var r = Reminders.For(new DateTime(2027, 3, 20), advisor: true, new ReminderCounts());
        Assert.Contains(r, x => x.At == new DateTime(2027, 3, 24, 10, 0, 0));
        Assert.Contains(r, x => x.At == new DateTime(2027, 3, 28, 10, 0, 0));
    }

    [Fact]
    public void MukellefAySonundanUcGunOnceVeSonGun()
    {
        var counts = Counts(("a", DocStatus.Draft), ("a", DocStatus.Draft), ("a", DocStatus.Question), ("a", DocStatus.Sent));
        var r = Reminders.For(new DateTime(2026, 12, 26, 12, 0, 0), advisor: false, counts);
        Assert.Equal(new DateTime(2026, 12, 28, 10, 0, 0), r[0].At);
        Assert.Equal("Ay bitiyor", r[0].Title);
        Assert.Equal("2 belge gönderilmedi, 1 belgede müşavirin notu var.", r[0].Body);
        Assert.Equal(new DateTime(2026, 12, 31, 10, 0, 0), r[1].At);
        Assert.Equal("Bugün ayın son günü", r[1].Title);
        Assert.Equal(new DateTime(2027, 1, 28, 10, 0, 0), r[2].At);
        Assert.Equal("Bu ayın fiş ve faturalarını müşavirine gönderdin mi?", r[2].Body);
    }

    [Fact]
    public void HerSeyGonderildiyseGenelCumleNumaralarTekrarEtmez()
    {
        var r = Reminders.For(new DateTime(2026, 12, 27), advisor: false, Counts(("a", DocStatus.Sent)));
        Assert.Equal("Bu ayın fiş ve faturalarını müşavirine gönderdin mi?", r[0].Body);
        var both = r.Concat(Reminders.For(new DateTime(2026, 12, 1), advisor: true, new ReminderCounts())).ToList();
        Assert.Equal(both.Count, both.Select(x => x.Id).Distinct().Count());
    }

    // --- rastgele firma yılı (scenarios_test): defter değişmezleri ---

    private const decimal Cents = 0.011m;

    public static TheoryData<int> Seeds => [11, 22, 33, 44, 55];

    [Theory]
    [MemberData(nameof(Seeds))]
    public void SenaryoDefterTutarli(int seed)
    {
        var w = World.Build(seed);
        var lines = Ledger.Journal(w.Docs, w.Assets, w.Company, new PostingConfig(), new DateOnly(2026, 1, 1), new DateOnly(2026, 12, 31),
            w.Staff, w.Moves);
        var rows = Ledger.TrialBalance(lines);
        decimal Bal(string a) => rows.Where(r => r.Account == a).Sum(r => r.Balance);

        // Her belgenin kaydı borç = alacak, eksi tutar yok.
        foreach (var d in w.Docs)
        {
            var e = Posting.Suggest(d, w.Company, new PostingConfig());
            Assert.True(Math.Abs(e.Sum(x => x.Debit) - e.Sum(x => x.Credit)) <= Cents, $"{d.Type} {d.Category} {d.Payment} {d.IsSale}");
            Assert.All(e, x => Assert.True(x.Debit >= 0 && x.Credit >= 0));
        }

        // Mizan denk.
        Assert.True(Math.Abs(rows.Sum(r => r.Debit) - rows.Sum(r => r.Credit)) <= Cents * rows.Count);

        // Bilanço denk ve dönem sonucu gelir tablosuyla aynı.
        var b = Ledger.Balance(rows);
        Assert.True(Money.Near(b.Assets, b.Liabilities), $"{b.Assets} {b.Liabilities}");
        Assert.True(Money.Near(b.Result, Ledger.Income(rows).Profit));

        // KDV özeti mizanla aynı (191 ve 391) ve devreden zinciri tutarlı.
        var months = Ledger.VatMonths(w.Docs, 2026, 12);
        Assert.True(Money.Near(Bal("191"), months.Sum(m => m.Deductible)));
        Assert.True(Money.Near(-Bal("391"), months.Sum(m => m.CalculatedTotal)));
        for (var i = 0; i < months.Count; i++)
        {
            var m = months[i];
            Assert.True(Math.Abs(m.CalculatedTotal - m.Deductible - m.CarryIn - (m.Payable - m.CarryOut)) <= Cents);
            Assert.True(m.Payable >= 0 && m.CarryOut >= 0);
            if (i > 0) Assert.Equal(months[i - 1].CarryOut, m.CarryIn);
        }

        // Cari toplamı mizandaki 120 + 320 ile aynı.
        Assert.True(Money.Near(Cari.Accounts(w.Docs, w.Moves, w.Company).Sum(c => c.Balance), Bal("120") + Bal("320")));

        // Bordro: brüt = net + kesintiler, tavan, kümülatif vergi; 335 = net ücretler.
        var rules = PayrollRules.ForYear(2026);
        foreach (var e in w.Staff)
        {
            var cumTax = 0m;
            Payslip? last = null;
            for (var m = 1; m <= 12; m++)
            {
                if (Payroll.Slip(e, 2026, m) is not { } s) continue;
                Assert.True(Math.Abs(s.Gross - (s.Net + s.EmployeeSgk + s.EmployeeUnemployment + s.IncomeTax + s.Stamp)) <= Cents);
                Assert.True(s.SgkBase <= rules.Ceiling * s.Days / 30 + Cents);
                Assert.True(s.IncomeTax >= 0 && s.Stamp >= 0 && s.Net > 0);
                cumTax += s.GrossTax;
                last = s;
            }
            if (last is not null) Assert.True(Math.Abs(cumTax - rules.Tax(last.CumulativeBase)) <= 0.12m);
        }
        var slips = Enumerable.Range(1, 12).SelectMany(m => Payroll.Of(w.Staff, 2026, m)).ToList();
        Assert.True(Money.Near(-Bal("335"), slips.Sum(s => s.Net)));
    }

    /// <summary>Rastgele ama tekrarlanabilir bir firma yılı (Flutter _World ile aynı kurgu).</summary>
    private sealed class World
    {
        private readonly Random _rnd;
        private World(int seed) => _rnd = new Random(seed);

        public Company Company { get; } = CompanyWithCar("Deneme Gıda Ltd.", "4829157365");
        public List<Document> Docs { get; } = [];
        public List<AssetEntry> Assets { get; } = [];
        public List<EmployeeEntry> Staff { get; } = [];
        public List<MoveEntry> Moves { get; } = [];

        private T Pick<T>(IReadOnlyList<T> xs) => xs[_rnd.Next(xs.Count)];
        private decimal Amount(decimal lo, decimal hi) => Money.R2(lo + (decimal)_rnd.NextDouble() * (hi - lo));
        private DateOnly Day() => new(2026, 1 + _rnd.Next(12), 1 + _rnd.Next(28));
        private string Party() => Vkn((100_000_000 + _rnd.Next(20) * 7919).ToString(System.Globalization.CultureInfo.InvariantCulture));

        private static string Vkn(string nine) =>
            Enumerable.Range(0, 10).Select(i => nine + (char)('0' + i)).First(TaxIds.TaxId.IsValidVkn);

        private List<VatLine> RandomLines()
        {
            var rates = new HashSet<int> { Pick([1, 10, 20]) };
            if (_rnd.Next(2) == 0) rates.Add(Pick([0, 1, 10, 20]));
            return [.. rates.Select(r => Line(Amount(10, 20000), r))];
        }

        private Document Doc(Direction dir, DocType type, Category cat, List<VatLine>? lines = null)
        {
            var party = Party();
            return BooksTests.Doc(dir, Day(), lines ?? RandomLines(), Pick([DocStatus.Approved, DocStatus.Exported]), Pick(Enum.GetValues<Payment>()),
                type, cat, party, $"Taraf {party[..4]}", Docs.Count.ToString(System.Globalization.CultureInfo.InvariantCulture));
        }

        public static World Build(int seed)
        {
            var w = new World(seed);
            var categories = Enum.GetValues<Category>();
            for (var i = 0; i < 200; i++)
            {
                switch (i % 5)
                {
                    case 0: w.Docs.Add(w.Doc(Direction.Purchase, DocType.Receipt, w.Pick(categories))); break;
                    case 1: w.Docs.Add(w.Doc(Direction.Purchase, w.Pick([DocType.EInvoice, DocType.EArchive]), w.Pick(categories))); break;
                    case 2:
                        w.Docs.Add(w.Doc(w.Pick([Direction.Purchase, Direction.Sale]), DocType.Freelance, Category.Service, [Line(w.Amount(1000, 50000))]));
                        break;
                    case 3: w.Docs.Add(w.Doc(Direction.Sale, w.Pick([DocType.EArchive, DocType.EInvoice]), Category.Other)); break;
                    default:
                        var credit = w.Docs.Where(d => d.Payment == Payment.Credit).ToList();
                        if (credit.Count == 0) break;
                        var d = w.Pick(credit);
                        var method = w.Pick(Enum.GetValues<MoveMethod>());
                        var paper = method is MoveMethod.Cheque or MoveMethod.Note;
                        var status = paper ? w.Pick(Enum.GetValues<PaperStatus>()) : PaperStatus.Settled;
                        var date = d.Day.AddDays(w._rnd.Next(20));
                        w.Moves.Add(new MoveEntry(Guid.NewGuid(), d.IsSale ? MoveKind.Collection : MoveKind.Payment, method, d.PartyName!, d.PartyTaxId,
                            date.Year > 2026 ? new DateOnly(2026, 12, 31) : date, w.Amount(1, (d.Total ?? 100) * 0.8m),
                            paper ? d.Day.AddDays(30) : null, "",
                            status == PaperStatus.Bounced && !d.IsSale ? PaperStatus.Settled : status,
                            paper && status != PaperStatus.Open ? new DateOnly(2026, 12, 20) : null, ""));
                        break;
                }
            }
            for (var i = 0; i < 3; i++)
            {
                w.Assets.Add(new AssetEntry(Guid.NewGuid(), $"Demirbaş {i}", w.Amount(5000, 200000), w.Day(), w.Pick([3, 4, 5, 10]),
                    w.Pick(Enum.GetValues<DepreciationMethod>())));
            }
            for (var i = 0; i < 4; i++)
            {
                var start = new DateOnly(2026, 1 + w._rnd.Next(11), 1 + w._rnd.Next(28));
                w.Staff.Add(new EmployeeEntry(Guid.NewGuid(), $"Çalışan {i}", "", "",
                    w.Pick([33030m, w.Amount(33030, 80000), w.Amount(80000, 400000)]),
                    w._rnd.Next(2) == 0 ? new DateOnly(2025, 1, 1) : start,
                    w._rnd.Next(4) == 0 ? start.AddDays(40 + w._rnd.Next(100)) : null,
                    w.Pick(Enum.GetValues<Incentive>())));
            }
            return w;
        }
    }
}
