using System.Globalization;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Tests;

// Örnekler Flutter sürümünün test/domain_test.dart dosyasından ("kontrol ve kayıt", "satış ve raporlar",
// "tutar"): iki sürüm aynı belgeye aynı denetimi ve aynı yevmiyeyi vermeli.
public class DocumentRulesTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 3, 9, 0, 0, TimeSpan.FromHours(3));
    private static readonly DateOnly Today = new(2026, 12, 5);
    private static readonly Guid User = Guid.CreateVersion7();

    /// <summary>Flutter'daki "Yılmaz Gıda": bilanço esası, binek aracı var.</summary>
    private static Company YilmazGida()
    {
        var c = Company.Create(null, "Yılmaz Gıda", "1234567890", BookType.Balance, Now);
        c.Update("Yılmaz Gıda", "1234567890", BookType.Balance, hasCar: true, address: null, taxOffice: null);
        return c;
    }

    private static readonly Company Company = YilmazGida();

    private static DocumentData Data(
        decimal? total = 2400m, Category category = Category.Fuel, string? number = "1",
        VatLine[]? lines = null, DocType type = DocType.Receipt, Payment payment = Payment.Card,
        Direction direction = Direction.Purchase, DateOnly? date = null, string? partyTaxId = "1234567890",
        string? buyerTaxId = null) =>
        new(direction, type, "Petrol Ofisi", partyTaxId, buyerTaxId, number, null, null,
            date ?? new DateOnly(2026, 12, 3), lines ?? [new VatLine(20, 2000m, 400m)], total, payment, category);

    private static Document Doc(DocumentData? data = null) => Document.Create(Guid.Empty, User, DocSource.Ocr, data ?? Data(), Now);

    private static IReadOnlyList<Issue> Check(Document d, params Document[] others) =>
        DocumentChecks.Check(d, Company, others, Today);

    private static string[] Lines(IEnumerable<Entry> entries) =>
        [.. entries.Select(e => string.Create(CultureInfo.InvariantCulture, $"{e.Account} {e.Debit:0.##} {e.Credit:0.##}"))];

    // --- tutar ---

    [Fact]
    public void TutarBicimi()
    {
        Assert.Equal("₺1.234,50", Money.Tl(1234.5m));
        Assert.Equal("0,07", Money.Tl(0.07m, symbol: false));
        Assert.Equal("-₺1.000.000,00", Money.Tl(-1_000_000m));
    }

    // Değerler metin: InlineData'daki double decimal'a kesin çevrilmez.
    [Theory]
    [InlineData("0.005", "0.01")]
    [InlineData("0.025", "0.03")]   // banker yuvarlaması 0,02 verirdi
    [InlineData("-0.025", "-0.03")]
    [InlineData("2.675", "2.68")]
    public void YarimKurusSifirdanUzagaYuvarlanir(string value, string expected) =>
        Assert.Equal(decimal.Parse(expected, CultureInfo.InvariantCulture), Money.R2(decimal.Parse(value, CultureInfo.InvariantCulture)));

    [Fact]
    public void KdvDahilTutardanAyirma()
    {
        Assert.Equal(new VatLine(20, 100m, 20m), VatLine.FromGross(20, 120m));
        Assert.Equal(new VatLine(10, 90.91m, 9.09m), VatLine.FromGross(10, 100m));
        Assert.Equal(new VatLine(1, 99.01m, 0.99m), VatLine.FromGross(1, 100m));
    }

    // --- kontrol ve kayıt ---

    [Fact]
    public void ToplamTutmuyorVeMukerrer()
    {
        var issues = Check(Doc(Data(total: 2500m)), Doc());
        var texts = issues.Select(i => i.Text).ToList();

        Assert.Contains("Toplam tutmuyor", texts);
        Assert.Contains("Mükerrer olabilir", texts);
        Assert.Equal(Level.Error, issues[0].Level);
    }

    [Fact]
    public void FaturaSiniri()
    {
        var d = Doc(Data(total: 14_400m, lines: [new VatLine(20, 12_000m, 2_400m)]));
        Assert.Contains("₺12.000 üstü fatura olmalı", Check(d).Select(i => i.Text));
    }

    [Fact]
    public void BinekAkaryakitKaydi70e30()
    {
        Assert.Equal(["770 1400 0", "689 600 0", "191 400 0", "309 0 2400"], Lines(Posting.Suggest(Doc(), Company)));
    }

    [Fact]
    public void SerbestMeslekStopaji()
    {
        var d = Doc(Data(category: Category.Service, type: DocType.Freelance,
            lines: [new VatLine(20, 10_000m, 2_000m)], payment: Payment.Bank));

        var e = Posting.Suggest(d, Company);

        Assert.Equal(e.Sum(x => x.Debit), e.Sum(x => x.Credit));
        Assert.Equal(2_000m, e.Single(x => x.Account == "360").Credit);
        Assert.Equal(10_000m, e.Single(x => x.Account == "102").Credit);
    }

    [Fact]
    public void VeresiyeSatisKaydi()
    {
        var sale = Doc(Data(direction: Direction.Sale, lines: [new VatLine(20, 1000m, 200m)], total: 1200m, payment: Payment.Credit));
        Assert.Equal(["120 1200 0", "600 0 1000", "391 0 200"], Lines(Posting.Suggest(sale, Company)));
    }

    [Fact]
    public void SerbestMeslekSatisindaStopaj()
    {
        var sale = Doc(Data(direction: Direction.Sale, type: DocType.Freelance, lines: [new VatLine(20, 10_000m, 2_000m)],
            total: 12_000m, payment: Payment.Bank));

        var e = Posting.Suggest(sale, Company);

        Assert.Equal(2_000m, e.Single(x => x.Account == "193").Debit);
        Assert.Equal(10_000m, e[0].Debit);
    }

    // --- denetimlerin geri kalanı (Flutter checks.dart dalları) ---

    [Fact]
    public void EksikBilgiHatalari()
    {
        var texts = Check(Doc(Data(total: null) with { Date = null })).Select(i => i.Text).ToList();
        Assert.Contains("Toplam okunamadı", texts);
        Assert.Contains("Tarih yok", texts);
    }

    [Fact]
    public void YarinKabulOburGunIleriTarih()
    {
        Assert.DoesNotContain("Tarih ileri bir gün", Check(Doc(Data(date: Today.AddDays(1)))).Select(i => i.Text));
        Assert.Contains("Tarih ileri bir gün", Check(Doc(Data(date: Today.AddDays(2)))).Select(i => i.Text));
    }

    [Theory]
    [InlineData(null, Level.Warning, "Satıcı vergi no yok")]
    [InlineData("1111111111", Level.Info, "Satıcı vergi no genel")]
    [InlineData("1234567891", Level.Error, "Vergi no geçersiz")]
    public void SaticiVergiNo(string? taxId, Level level, string text) =>
        Assert.Contains(new Issue(level, text), Check(Doc(Data(partyTaxId: taxId))));

    [Fact]
    public void AliciBaskaFirma()
    {
        Assert.Contains("Alıcı başka firma", Check(Doc(Data(buyerTaxId: "9876543210"))).Select(i => i.Text));
        Assert.DoesNotContain("Alıcı başka firma", Check(Doc(Data(buyerTaxId: "1234567890"))).Select(i => i.Text));
        Assert.DoesNotContain("Alıcı başka firma", Check(Doc(Data(buyerTaxId: "11111111111"))).Select(i => i.Text));
    }

    [Fact]
    public void KdvAyrimiYokVeEskiOran()
    {
        Assert.Contains("KDV ayrımı yok", Check(Doc(Data(lines: []))).Select(i => i.Text));
        Assert.Contains("Eski ya da geçersiz oran %18",
            Check(Doc(Data(lines: [new VatLine(18, 2033.90m, 366.10m)]))).Select(i => i.Text));
    }

    [Fact]
    public void KurusFarkiToplamiBozmaz() =>
        Assert.DoesNotContain("Toplam tutmuyor", Check(Doc(Data(total: 2400.04m))).Select(i => i.Text));

    [Fact]
    public void DemirbasSinirAltindaDogrudanGider()
    {
        var small = Doc(Data(category: Category.Fixture, lines: [new VatLine(20, 12_000m, 2_400m)], total: 14_400m, type: DocType.EInvoice));
        var big = Doc(Data(category: Category.Fixture, lines: [new VatLine(20, 12_000.01m, 2_400m)], total: 14_400.01m, type: DocType.EInvoice));

        Assert.Contains(new Issue(Level.Info, "Doğrudan gider yazılabilir"), Check(small));
        Assert.Equal("770", Posting.Suggest(small, Company)[0].Account);
        Assert.Equal("255", Posting.Suggest(big, Company)[0].Account);
    }

    [Fact]
    public void HazirOlanYalnizBilgiNotuTasir()
    {
        var clean = Doc(Data(category: Category.Food));
        Assert.True(DocumentChecks.IsReady(Check(clean)));
        Assert.False(DocumentChecks.IsReady(Check(Doc())));   // binek uyarısı
        Assert.Equal(new Issue(Level.Info, "Yazıdan okundu"), DocumentChecks.Headline(clean, Check(clean)));
    }

    [Fact]
    public void IkiOranliBelgeBasligi()
    {
        var d = Doc(Data(category: Category.Market, lines: [new VatLine(1, 100m, 1m), new VatLine(20, 100m, 20m)], total: 221m));
        Assert.Equal(new Issue(Level.Info, "İki KDV oranı ayrıldı"), DocumentChecks.Headline(d, Check(d)));
    }

    // --- belgenin yaşamı ---

    [Fact]
    public void GonderOnaylaNotSilinir()
    {
        var d = Doc();
        d.Submit();
        d.Ask(User, "Bu fiş hangi araca ait?", Now);
        Assert.Equal(DocStatus.Question, d.Status);
        Assert.Equal("Bu fiş hangi araca ait?", d.Note);

        d.Approve(User, Now);

        Assert.Equal(DocStatus.Approved, d.Status);
        Assert.Null(d.Note);
        Assert.Equal(User, d.ReviewedBy);
    }

    [Fact]
    public void TaslakOnaylanamazOnayliBelgeDegismez()
    {
        var d = Doc();
        Assert.Throws<DomainException>(() => d.Approve(User, Now));
        Assert.Throws<DomainException>(() => d.Ask(User, "?", Now));

        d.Submit();
        d.Approve(User, Now);

        Assert.Throws<DomainException>(() => d.Update(Data(total: 1m)));
        Assert.Throws<DomainException>(() => d.Reject(User, "geç", Now));
        Assert.Throws<DomainException>(() => d.Submit());
    }

    [Fact]
    public void ReddedilenDuzeltilipYenidenGonderilir()
    {
        var d = Doc();
        d.Submit();
        Assert.Throws<DomainException>(() => d.Reject(User, "  ", Now));   // nedensiz ret yok
        d.Reject(User, "Fiş okunmuyor, yeniden çekin.", Now);

        d.Update(Data(total: 2400m));
        d.Submit();

        Assert.Equal(DocStatus.Sent, d.Status);
    }

    [Fact]
    public void KuyruktakiBelgeDegistirilemez()
    {
        var d = Doc();
        d.Update(Data(total: 2400m));   // taslak: serbest
        d.Submit();

        // Müşavir incelerken içerik değişirse görmediği tutarı onaylar.
        var ex = Assert.Throws<DomainException>(() => d.Update(Data(total: 1m)));
        Assert.Equal("Müşavire gönderilmiş belge değiştirilemez; soru ya da ret gelirse düzeltilir.", ex.Message);

        d.Ask(User, "Tutar doğru mu?", Now);
        d.Update(Data(total: 2400m));   // soru gelince mükellef düzeltir
    }

    [Fact]
    public void TutarVeBelirsizAlanSinirli()
    {
        Assert.Throws<DomainException>(() => Doc(Data(total: 1_000_000_000_000m)));
        Assert.Throws<DomainException>(() => Doc(Data(lines: [new VatLine(20, 1_000_000_000_000m, 0m)])));
        Assert.Throws<DomainException>(() => Doc(Data() with { Uncertain = ["seller", "<script>"] }));
        Assert.Equal(["seller", "total"], Doc(Data() with { Uncertain = ["seller", "total", "seller"] }).Uncertain);
    }

    [Fact]
    public void TarihsizBelgeninGunuTurkiyeSaatiyle()
    {
        // 1 Ocak 01:00 TR = 31 Aralık 22:00 UTC: kural yılı yeni yıl olmalı.
        var d = Document.Create(Guid.Empty, User, DocSource.Manual, Data() with { Date = null },
            new DateTimeOffset(2026, 12, 31, 22, 0, 0, TimeSpan.Zero));
        Assert.Equal(new DateOnly(2027, 1, 1), d.Day);
    }

    [Fact]
    public void GecersizSatirlarReddedilir()
    {
        Assert.Throws<DomainException>(() => Doc(Data(lines: [new VatLine(120, 1m, 1m)])));
        Assert.Throws<DomainException>(() => Doc(Data(lines: [new VatLine(20, -1m, 0m)])));
        Assert.Throws<DomainException>(() => Doc(Data(total: -5m)));
        Assert.Throws<DomainException>(() => Doc(Data(lines: [.. Enumerable.Repeat(new VatLine(20, 1m, 0.2m), 11)])));
    }

    [Fact]
    public void TanimsizEnumDegeriReddedilir()
    {
        // JSON'da "receipt, eInvoice, ..." birleşimi 7 gibi tanımsız bir değer üretir.
        Assert.Throws<DomainException>(() => Doc(Data() with { Type = (DocType)7 }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Category = (Category)15 }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Payment = (Payment)9 }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Direction = (Direction)2 }));
        Assert.Throws<DomainException>(() => Document.Create(Guid.Empty, User, (DocSource)3, Data(), Now));
        Assert.Throws<DomainException>(() => Doc().Update(Data() with { Type = (DocType)7 }));
    }

    [Fact]
    public void FaturaKalemleriDenetlenirBirimVarsayilanAdet()
    {
        var doc = Doc(Data() with
        {
            Items = [new InvoiceItem("  Danışmanlık  ", 2m, "", 1500m, 20)],
            PartyAddress = " Moda Cad. 1 ",
            PartyTaxOffice = "Kadıköy",
        });
        Assert.Equal(new InvoiceItem("Danışmanlık", 2m, "Adet", 1500m, 20), Assert.Single(doc.Items));
        Assert.Equal(("Moda Cad. 1", "Kadıköy"), (doc.PartyAddress, doc.PartyTaxOffice));

        Assert.Throws<DomainException>(() => Doc(Data() with { Items = [new InvoiceItem("A", 0m, "Adet", 1m, 20)] }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Items = [new InvoiceItem("A", 1m, "Adet", -1m, 20)] }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Items = [new InvoiceItem("A", 1m, "Adet", 1m, 101)] }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Items = [new InvoiceItem(" ", 1m, "Adet", 1m, 20)] }));
        Assert.Throws<DomainException>(() => Doc(Data() with { Items = [.. Enumerable.Repeat(new InvoiceItem("A", 1m, "Adet", 1m, 20), 101)] }));
    }

    [Fact]
    public void HataliDuzeltmeBelgeyiYariDegistirmez()
    {
        var doc = Doc();
        Assert.Throws<DomainException>(() => doc.Update(Data() with { PartyName = "Yeni ad", Items = [new InvoiceItem("", 1m, "Adet", 1m, 20)] }));
        Assert.NotEqual("Yeni ad", doc.PartyName);
    }

    [Fact]
    public void YalnizTaslakSilinir()
    {
        var doc = Doc();
        doc.EnsureDeletable();
        doc.Submit();
        Assert.Throws<DomainException>(doc.EnsureDeletable);
    }

    [Fact]
    public void IstekKimligiSaklanirBelgeKimliginiSunucuVerir()
    {
        var request = Guid.NewGuid();
        var doc = Document.Create(Guid.Empty, User, DocSource.Ocr, Data(), Now, request);
        Assert.Equal(request, doc.ClientRequestId);
        Assert.NotEqual(request, doc.Id);
        Assert.Throws<DomainException>(() => Document.Create(Guid.Empty, User, DocSource.Ocr, Data(), Now, Guid.Empty));
    }

    [Fact]
    public void DevKalemTutariTasmadanReddedilir()
    {
        var huge = 1_000_000_000_000_000m;
        Assert.Throws<DomainException>(() => Doc(Data() with { Items = [new InvoiceItem("A", huge, "Adet", huge, 20)] }));
    }

    [Fact]
    public void OnaylanmisBelgeninGoruntusuDegismez()
    {
        var doc = Doc();
        doc.AttachFile(Guid.NewGuid(), FileKind.Jpeg, Now);
        Assert.True(doc.HasImage);
        doc.Submit();
        doc.Approve(User, Now);
        Assert.Throws<DomainException>(() => doc.AttachFile(Guid.NewGuid(), FileKind.Jpeg, Now));
    }

    [Fact]
    public void PdfEkliBelgeGoruntuSayilmaz()
    {
        var doc = Doc();
        doc.AttachFile(Guid.NewGuid(), FileKind.Pdf, Now);
        Assert.True(doc.HasFile);
        Assert.False(doc.HasImage);
        Assert.Equal(FileKind.Pdf, doc.FileKind);
    }
}
