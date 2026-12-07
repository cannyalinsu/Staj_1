using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using Mizan.Domain.TaxIds;
using Mizan.Tests.Shared;

namespace Mizan.Domain.Tests;

/// <summary>Karekod örnekleri Flutter'dan (test/domain_test.dart 'karekod', test/scenarios_test.dart 'farklı karekodlar').</summary>
public sealed class QrReaderTests
{
    internal static string Vkn(string nine) => Enumerable.Range(0, 10).Select(i => $"{nine}{i}").First(TaxId.IsValidVkn);

    private static readonly string Petrol = Vkn("681045329");
    private static readonly string Lokanta = Vkn("301228754");
    private static readonly string Eczane = Vkn("550731906");

    private static string Qr(params (string Key, string Value)[] m) =>
        "{" + string.Join(',', m.Select(e => $"\"{e.Key}\":\"{e.Value}\"")) + "}";

    [Fact]
    public void EArsivIkiOranBosluluAnahtar()
    {
        var r = QrReader.Parse("{\"vkntckn\":\"1234567890\",\"avkntckn\":\"11111111111\",\"senaryo\":\"EARSIVFATURA\",\"tip\":\"SATIS\","
            + "\"tarih\":\"2026-12-02\",\"no\":\"GIB2026000000001\",\"ettn\":\"abc\",\"parabirimi\":\"TRY\",\"malhizmettoplam\":\"1050.00\","
            + "\"kdvmatrah(20)\":\"1000.00\",\"hesaplanankdv(20)\":\"200.00\",\"kdvmatrah (10)\":\"50.00\",\"hesaplanankdv (10)\":\"5.00\","
            + "\"vergidahil\":\"1255.00\",\"odenecek\":\"1255.00\"}")!;
        Assert.Equal(DocType.EArchive, r.Type);
        Assert.Equal([10, 20], r.Lines.Select(l => l.Rate));
        Assert.Equal(1255m, r.Total);
        Assert.Equal(new DateOnly(2026, 12, 2), r.Date);
        Assert.Equal(["seller"], r.Uncertain);
        Assert.Equal(DocSource.Qr, r.Source);
        Assert.Equal("GIB2026000000001", r.Number);
    }

    [Fact]
    public void KarekodOlmayanMetin() => Assert.Null(QrReader.Parse("https://example.com"));

    [Fact]
    public void EFaturaUcOranliAliciVkn()
    {
        var r = QrReader.Parse(Qr(("vkntckn", Petrol), ("avkntckn", Lokanta), ("senaryo", "TEMELFATURA"), ("tip", "SATIS"),
            ("tarih", "2026-11-30"), ("no", "ABC2026000000123"), ("ettn", "7f1c2d3e-0000-4000-8000-000000000001"), ("parabirimi", "TRY"),
            ("kdvmatrah(1)", "1000.00"), ("hesaplanankdv(1)", "10.00"), ("kdvmatrah(10)", "500.00"), ("hesaplanankdv(10)", "50.00"),
            ("kdvmatrah(20)", "2000.00"), ("hesaplanankdv(20)", "400.00"), ("vergidahil", "3960.00"), ("odenecek", "3960.00")))!;
        Assert.Equal(DocType.EInvoice, r.Type);
        Assert.Equal([1, 10, 20], r.Lines.Select(l => l.Rate));
        Assert.Equal(3960m, r.Total);
        Assert.Equal(Lokanta, r.BuyerTaxId);
        Assert.Equal(new DateOnly(2026, 11, 30), r.Date);
        Assert.Equal(new VatLine(10, 500m, 50m), r.Lines[1]);
    }

    [Fact]
    public void EArsivBireyselAlici()
    {
        var r = QrReader.Parse(Qr(("vkntckn", Eczane), ("avkntckn", "10000000146"), ("senaryo", "EARSIVFATURA"), ("tip", "SATIS"),
            ("tarih", "2026-12-02"), ("no", "GIB2026000000777"), ("ettn", "e"), ("parabirimi", "TRY"),
            ("kdvmatrah(20)", "100.00"), ("hesaplanankdv(20)", "20.00"), ("vergidahil", "120.00"), ("odenecek", "120.00")))!;
        Assert.Equal(DocType.EArchive, r.Type);
        Assert.Equal("10000000146", r.BuyerTaxId);
        Assert.Equal(120m, r.Total);
    }

    [Fact]
    public void SerbestMeslekMakbuzu()
    {
        var r = QrReader.Parse(Qr(("vkntckn", Eczane), ("tarih", "2026-12-01"), ("no", "SMM2026000000001"), ("ettn", "s"),
            ("brutucret", "10000.00"), ("kdvtutari", "2000.00"), ("tahsilat", "10000.00")))!;
        Assert.Equal(DocType.Freelance, r.Type);
        Assert.Equal(Category.Service, r.Category);
        Assert.Equal(new VatLine(20, 10000m, 2000m), r.Lines.Single());
        Assert.Equal(10000m, r.Total);
    }

    [Fact]
    public void KdvYazmiyorsaMatrahtanHesaplanir()
    {
        var r = QrReader.Parse(Qr(("vkntckn", Petrol), ("kdvmatrah(8)", "12.35"), ("odenecek", "13.34")))!;
        Assert.Equal(new VatLine(8, 12.35m, 0.99m), r.Lines.Single());
        Assert.Contains("date", r.Uncertain);
    }

    [Fact]
    public void GecersizVknVeTarihKontrolEdilir()
    {
        var r = QrReader.Parse(Qr(("vkntckn", "1234567891"), ("tarih", "2026-13-45"), ("ettn", "x")))!;
        Assert.Equal(["date", "seller", "taxId", "total"], r.Uncertain.Order(StringComparer.Ordinal));
    }

    [Theory]
    [InlineData("{")]
    [InlineData("{\"vkntckn\":123}")]
    [InlineData("{\"vkntckn\":\"1\",\"kdvmatrah(20)\":\"abc\",\"odenecek\":\"-5\"}")]
    [InlineData("{\"kdvmatrah(999)\":\"1e308\",\"hesaplanankdv(999)\":\"1e308\"}")]
    [InlineData("{\"vkntckn\":\"1\",\"kdvmatrah(99999999999999999999)\":\"1\"}")]
    [InlineData("{\"vkntckn\":\"1\",\"kdvmatrah(999)\":\"79228162514264337593543950335\"}")]
    [InlineData("{\"vkntckn\":\"1\",\"brutucret\":\"0.0000001\",\"kdvtutari\":\"79228162514264337593543950335\"}")]
    [InlineData("[1,2,3]")]
    [InlineData("null")]
    [InlineData("{\"__proto__\":{\"x\":1}}")]
    [InlineData("{\"a\":[[[[[[[[[[[[1]]]]]]]]]]]]}")]
    public void BozukVeKotuNiyetliKarekodlarCokertmez(string s)
    {
        var r = QrReader.Parse(s);
        // Okunan ne olursa olsun belgeye çevrilebilmeli (sığmayan atılır).
        if (r is not null) Document.Create(Guid.NewGuid(), Guid.NewGuid(), r.Source, r.ToData(Direction.Purchase), DateTimeOffset.UtcNow);
    }

    [Fact]
    public void UzunVknCokertmez()
    {
        var r = QrReader.Parse("{\"vkntckn\":\"" + new string('9', 5000) + "\",\"tarih\":\"2026-13-45\"}")!;
        var data = r.ToData(Direction.Purchase);
        Assert.Null(data.PartyTaxId);
        Assert.Contains("taxId", data.Uncertain!);
    }

    [Fact]
    public void RastgeleMetinCokertmez()
    {
        var rnd = new Random(7);
        const string alphabet = "{}\":,ABCÇ0123456789 .()%-vkntcrhsplaodemr";
        for (var i = 0; i < 2000; i++)
        {
            var s = "{" + new string([.. Enumerable.Range(0, rnd.Next(200)).Select(_ => alphabet[rnd.Next(alphabet.Length)])]);
            var r = QrReader.Parse(s);
            if (r is not null) Document.Create(Guid.NewGuid(), Guid.NewGuid(), r.Source, r.ToData(Direction.Purchase), DateTimeOffset.UtcNow);
        }
    }
}

public sealed class ReadResultTests
{
    [Fact]
    public void SatistaKarsiTarafAlicidir()
    {
        var r = new ReadResult(DocSource.Xml) { PartyName = "Biz", PartyTaxId = "1234567890", BuyerName = "Müşteri", BuyerTaxId = "10000000146" };
        var data = r.ToData(Direction.Sale);
        Assert.Equal("Müşteri", data.PartyName);
        Assert.Equal("10000000146", data.PartyTaxId);
        Assert.Null(data.BuyerTaxId);
    }

    [Fact]
    public void SigmayanDegerAtilirVeKontrolEdilir()
    {
        var r = new ReadResult(DocSource.Qr)
        {
            Number = new string('9', 60),
            PartyName = "Ad\u0007",
            Total = -5,
            Lines = [new VatLine(999, 1, 1), new VatLine(20, 100, 20)],
        };
        var data = r.ToData(Direction.Purchase);
        Assert.Null(data.Number);
        Assert.Null(data.PartyName);
        Assert.Null(data.Total);
        Assert.Equal([new VatLine(20, 100, 20)], data.Lines);
        Assert.Equal(["lines", "number", "seller", "total"], data.Uncertain);
    }
}

/// <summary>Örnek XML'ler Flutter'ın lib/domain/ubl.dart çıktısı biçiminde (ublInvoice) ve gerçek e-Fatura yapısında.</summary>
public sealed class UblReaderTests
{
    private static readonly string Seller = QrReaderTests.Vkn("681045329");

    private static string Party(string tag, string scheme, string id, string inner) =>
        $"<cac:{tag}><cac:Party><cac:PartyIdentification><cbc:ID schemeID=\"MERSISNO\">0123456789000015</cbc:ID></cac:PartyIdentification>"
        + $"<cac:PartyIdentification><cbc:ID schemeID=\"{scheme}\">{id}</cbc:ID></cac:PartyIdentification>{inner}</cac:Party></cac:{tag}>";

    private static string Sub(string @base, string vat, string rate, string code = "0015") =>
        $"<cac:TaxSubtotal><cbc:TaxableAmount currencyID=\"TRY\">{@base}</cbc:TaxableAmount><cbc:TaxAmount currencyID=\"TRY\">{vat}</cbc:TaxAmount>"
        + $"<cbc:Percent>{rate}</cbc:Percent><cac:TaxCategory><cac:TaxScheme><cbc:Name>KDV</cbc:Name><cbc:TaxTypeCode>{code}</cbc:TaxTypeCode></cac:TaxScheme></cac:TaxCategory></cac:TaxSubtotal>";

    private static byte[] Invoice(string profile = "EARSIVFATURA", string taxTotal = "", string money = "", string extra = "") => TestFiles.Ubl(
        "<cbc:UBLVersionID>2.1</cbc:UBLVersionID><cbc:CustomizationID>TR1.2</cbc:CustomizationID>"
        + $"<cbc:ProfileID>{profile}</cbc:ProfileID><cbc:ID>GIB2026000000042</cbc:ID><cbc:CopyIndicator>false</cbc:CopyIndicator>"
        + "<cbc:UUID>7F1C2D3E-0000-4000-8000-000000000001</cbc:UUID><cbc:IssueDate>2026-12-03</cbc:IssueDate><cbc:InvoiceTypeCode>SATIS</cbc:InvoiceTypeCode>"
        + extra
        + Party("AccountingSupplierParty", "VKN", Seller, "<cac:PartyName><cbc:Name>Pasta &amp; Börek Ltd.</cbc:Name></cac:PartyName>")
        + Party("AccountingCustomerParty", "TCKN", "10000000146", "<cac:Person><cbc:FirstName>Ayşe</cbc:FirstName><cbc:FamilyName>Demir</cbc:FamilyName></cac:Person>")
        + (taxTotal.Length > 0 ? taxTotal
            : $"<cac:TaxTotal><cbc:TaxAmount currencyID=\"TRY\">100.00</cbc:TaxAmount>{Sub("500.00", "50.00", "10")}{Sub("250.00", "50.00", "20")}{Sub("40.00", "2.00", "5", "0071")}</cac:TaxTotal>")
        + "<cac:LegalMonetaryTotal><cbc:LineExtensionAmount currencyID=\"TRY\">750.00</cbc:LineExtensionAmount>"
        + "<cbc:TaxInclusiveAmount currencyID=\"TRY\">850.00</cbc:TaxInclusiveAmount>"
        + (money.Length > 0 ? money : "<cbc:PayableAmount currencyID=\"TRY\">850.00</cbc:PayableAmount>") + "</cac:LegalMonetaryTotal>"
        + "<cac:InvoiceLine><cbc:ID>1</cbc:ID><cac:TaxTotal>" + Sub("500.00", "50.00", "10") + "</cac:TaxTotal></cac:InvoiceLine>");

    [Fact]
    public void TumAlanlarKesinGelir()
    {
        var r = UblReader.Read(Invoice())!;
        Assert.Equal(DocSource.Xml, r.Source);
        Assert.Equal(DocType.EArchive, r.Type);
        Assert.Equal(Seller, r.PartyTaxId);
        Assert.Equal("Pasta & Börek Ltd.", r.PartyName);
        Assert.Equal("10000000146", r.BuyerTaxId);
        Assert.Equal("Ayşe Demir", r.BuyerName);
        Assert.Equal("GIB2026000000042", r.Number);
        Assert.Equal("7F1C2D3E-0000-4000-8000-000000000001", r.Ettn);
        Assert.Equal(new DateOnly(2026, 12, 3), r.Date);
        // Satır düzeyi alt toplamı ve ÖTV (0071) KDV satırı sayılmaz.
        Assert.Equal([new VatLine(10, 500m, 50m), new VatLine(20, 250m, 50m)], r.Lines);
        Assert.Equal(850m, r.Total);
        Assert.Empty(r.Uncertain);
    }

    [Fact]
    public void BelgeKurallarindanGecer()
    {
        var data = UblReader.Read(Invoice())!.ToData(Direction.Purchase);
        var doc = Document.Create(Guid.NewGuid(), Guid.NewGuid(), DocSource.Xml, data, DateTimeOffset.UtcNow);
        Assert.Equal(850m, doc.Total);
        Assert.Equal(Seller, doc.PartyTaxId);
        Assert.Empty(doc.Uncertain);
    }

    [Fact]
    public void TemelFaturaEFaturadir() => Assert.Equal(DocType.EInvoice, UblReader.Read(Invoice("TEMELFATURA"))!.Type);

    [Fact]
    public void TevkifattaToplamVergilerDahilTutardir()
    {
        const string payable = "<cbc:PayableAmount currencyID=\"TRY\">825.00</cbc:PayableAmount>";
        Assert.Equal(825m, UblReader.Read(Invoice(money: payable))!.Total);
        var withheld = UblReader.Read(Invoice(money: payable,
            extra: "<cac:WithholdingTaxTotal><cbc:TaxAmount currencyID=\"TRY\">25.00</cbc:TaxAmount></cac:WithholdingTaxTotal>"))!;
        Assert.Equal(850m, withheld.Total);
    }

    [Fact]
    public void DovizKurlaCevrilirVeKontrolEdilir()
    {
        var r = UblReader.Read(TestFiles.Ubl("<cbc:ID>ABC2026000000001</cbc:ID><cbc:IssueDate>2026-12-03</cbc:IssueDate>"
            + "<cbc:DocumentCurrencyCode>USD</cbc:DocumentCurrencyCode>"
            + "<cac:PricingExchangeRate><cbc:SourceCurrencyCode>USD</cbc:SourceCurrencyCode><cbc:CalculationRate>35.5</cbc:CalculationRate></cac:PricingExchangeRate>"
            + $"<cac:TaxTotal>{Sub("100.00", "20.00", "20")}</cac:TaxTotal>"
            + "<cac:LegalMonetaryTotal><cbc:PayableAmount currencyID=\"USD\">120.00</cbc:PayableAmount></cac:LegalMonetaryTotal>"))!;
        Assert.Equal(4260m, r.Total);
        Assert.Equal(new VatLine(20, 3550m, 710m), r.Lines.Single());
        Assert.Contains("total", r.Uncertain);
        Assert.Contains("lines", r.Uncertain);
    }

    [Fact]
    public void KursuzDovizTutariOkunmaz()
    {
        var r = UblReader.Read(TestFiles.Ubl("<cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode>"
            + "<cac:LegalMonetaryTotal><cbc:PayableAmount currencyID=\"EUR\">120.00</cbc:PayableAmount></cac:LegalMonetaryTotal>"))!;
        Assert.Null(r.Total);
    }

    [Fact]
    public void EksikAlanlarKontrolEdilir()
    {
        var r = UblReader.Read(TestFiles.Ubl(""))!;
        Assert.Equal(["date", "lines", "number", "seller", "taxId", "total"], r.Uncertain.Order(StringComparer.Ordinal));
        Assert.True(r.IsEmpty);
    }

    [Theory]
    [InlineData("<cac:TaxTotal>" + "<cac:TaxSubtotal><cbc:TaxableAmount>1e5</cbc:TaxableAmount><cbc:TaxAmount>x</cbc:TaxAmount><cbc:Percent>20</cbc:Percent></cac:TaxSubtotal></cac:TaxTotal>")]
    [InlineData("<cac:LegalMonetaryTotal><cbc:PayableAmount>-5</cbc:PayableAmount></cac:LegalMonetaryTotal>")]
    [InlineData("<cac:LegalMonetaryTotal><cbc:PayableAmount>79228162514264337593543950335</cbc:PayableAmount></cac:LegalMonetaryTotal>")]
    [InlineData("<cbc:DocumentCurrencyCode>USD</cbc:DocumentCurrencyCode><cac:PricingExchangeRate><cbc:CalculationRate>79228162514264337593543950335</cbc:CalculationRate></cac:PricingExchangeRate><cac:LegalMonetaryTotal><cbc:PayableAmount>999999999999</cbc:PayableAmount></cac:LegalMonetaryTotal>")]
    [InlineData("<cbc:ID>" + "çok uzun belge numarası çok uzun belge numarası çok uzun</cbc:ID><cbc:UUID>0123456789012345678901234567890123456789</cbc:UUID>")]
    public void KotuDegerlerBelgeyiBozmaz(string body)
    {
        var r = UblReader.Read(TestFiles.Ubl(body))!;
        Document.Create(Guid.NewGuid(), Guid.NewGuid(), r.Source, r.ToData(Direction.Purchase), DateTimeOffset.UtcNow);
    }

    [Fact]
    public void UblOlmayanXmlOkunmaz()
    {
        Assert.Null(UblReader.Read("<?xml version=\"1.0\"?><Invoice/>"u8.ToArray()));
        Assert.Null(UblReader.Read("bozuk"u8.ToArray()));
    }

    [Theory]
    [InlineData(100_000)]
    [InlineData(70)]
    public void DerinXmlReddedilirSurecCokmez(int depth)
    {
        var xml = TestFiles.Ubl("<cbc:ID>" + string.Concat(Enumerable.Repeat("<a>", depth)) + "1" + string.Concat(Enumerable.Repeat("</a>", depth)) + "</cbc:ID>");
        Assert.Null(UblReader.Read(xml));
        Assert.Throws<DomainException>(() => DocumentFile.Read("fatura.xml", xml));
    }

    [Fact]
    public void AltOgeMetniAlanaKatilmaz()
    {
        var r = UblReader.Read(TestFiles.Ubl("<cbc:ID>ABC<x>gizli</x>2026</cbc:ID>"))!;
        Assert.Equal("ABC2026", r.Number);
    }

    [Fact]
    public void DtdReddedilir() => Assert.Null(UblReader.Read(
        "<?xml version=\"1.0\"?><!DOCTYPE x [<!ENTITY e SYSTEM \"file:///c:/windows/win.ini\">]><Invoice xmlns=\"urn:oasis:names:specification:ubl:schema:xsd:Invoice-2\">&e;</Invoice>"u8.ToArray()));
}

/// <summary>GİB e-Arşiv PDF görünümünün metin katmanı (satır satır).</summary>
public sealed class InvoiceTextReaderTests
{
    private static readonly string Seller = QrReaderTests.Vkn("681045329");

    private static string[] Pdf(string totals) =>
    [
        "AKDENİZ PETROL A.Ş.",
        "Atatürk Cad. No:5 Kadıköy/İstanbul",
        "Vergi Dairesi: KADIKÖY",
        $"VKN: {Seller}",
        "e-ARŞİV FATURA",
        "SAYIN",
        "Ayşe Demir",
        "TCKN: 10000000146",
        "ETTN: 7F1C2D3E-0000-4000-8000-000000000001",
        "Özelleştirme No: TR1.2",
        "Senaryo: EARSIVFATURA",
        "Fatura Tipi: SATIS",
        "Fatura No: GIB2026000000042",
        "Fatura Tarihi: 03-12-2026",
        .. totals.Split('\n'),
    ];

    [Fact]
    public void EArsivPdfMetni()
    {
        var r = InvoiceTextReader.Parse(Pdf(
            "Mal Hizmet Toplam Tutarı 1.500,00 TL\nKDV Matrahı(%10) 500,00 TL\nKDV Matrahı(%20) 1.000,00 TL\n"
            + "Hesaplanan KDV(%10) 50,00 TL\nHesaplanan KDV(%20) 200,00 TL\nVergiler Dahil Toplam Tutar 1.750,00 TL\nÖdenecek Tutar 1.750,00 TL"))!;
        Assert.Equal(DocSource.Pdf, r.Source);
        Assert.Equal(DocType.EArchive, r.Type);
        Assert.Equal("AKDENİZ PETROL A.Ş.", r.PartyName);
        Assert.Equal(Seller, r.PartyTaxId);
        Assert.Equal("10000000146", r.BuyerTaxId);
        Assert.Equal("7f1c2d3e-0000-4000-8000-000000000001", r.Ettn);
        Assert.Equal("GIB2026000000042", r.Number);
        Assert.Equal(new DateOnly(2026, 12, 3), r.Date);
        Assert.Equal([new VatLine(10, 500m, 50m), new VatLine(20, 1000m, 200m)], r.Lines);
        Assert.Equal(1750m, r.Total);
        Assert.Equal(["seller"], r.Uncertain);
    }

    [Fact]
    public void TekOrandaMatrahToplamdanCikar()
    {
        var r = InvoiceTextReader.Parse(Pdf("Hesaplanan KDV (%20) : 200,00 TL\nVergiler Dahil Toplam Tutar: 1.200,00 TL"))!;
        Assert.Equal(new VatLine(20, 1000m, 200m), r.Lines.Single());
        Assert.DoesNotContain("lines", r.Uncertain);
    }

    [Fact]
    public void MatrahYoksaKdvdenHesaplanirVeKontrolEdilir()
    {
        var r = InvoiceTextReader.Parse(Pdf("Hesaplanan KDV(%10) 50,00 TL\nHesaplanan KDV(%20) 200,00 TL\nVergiler Dahil Toplam Tutar 1.750,00 TL"))!;
        Assert.Equal([new VatLine(10, 500m, 50m), new VatLine(20, 1000m, 200m)], r.Lines);
        Assert.Contains("lines", r.Uncertain);
    }

    [Fact]
    public void TevkifatSatiriKdvSayilmaz()
    {
        var r = InvoiceTextReader.Parse(Pdf("Hesaplanan KDV(%20) 200,00 TL\nHesaplanan KDV Tevkifat(%50) 100,00 TL\n"
            + "Vergiler Dahil Toplam Tutar 1.200,00 TL\nÖdenecek Tutar 1.100,00 TL"))!;
        Assert.Equal(new VatLine(20, 1000m, 200m), r.Lines.Single());
        Assert.Equal(1200m, r.Total);
    }

    [Fact]
    public void UzunBosluktaGeriIzlemeYok()
    {
        var watch = System.Diagnostics.Stopwatch.StartNew();
        InvoiceTextReader.Parse(["ETTN: 7f1c2d3e-0000-4000-8000-000000000001", "Ödenecek Tutar" + new string(' ', 190_000) + "x",
            "Hesaplanan KDV" + new string(' ', 190_000) + "(%x"]);
        Assert.True(watch.Elapsed < TimeSpan.FromSeconds(2), watch.Elapsed.ToString());
    }

    [Fact]
    public void EFaturaOlmayanMetin() => Assert.Null(InvoiceTextReader.Parse(["KARDEŞLER MARKET", "TOPLAM *276,00"]));

    [Fact]
    public void RastgeleMetinCokertmez()
    {
        var rnd = new Random(7);
        const string alphabet = "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ0123456789 .,:*%/-()ETTNVKFaturNoHesaplnKDV\n";
        for (var i = 0; i < 2000; i++)
        {
            var s = "ETTN: 7f1c2d3e-0000-4000-8000-000000000001\n" + new string([.. Enumerable.Range(0, rnd.Next(400)).Select(_ => alphabet[rnd.Next(alphabet.Length)])]);
            var r = InvoiceTextReader.Parse(s.Split('\n'))!;
            Document.Create(Guid.NewGuid(), Guid.NewGuid(), r.Source, r.ToData(Direction.Purchase), DateTimeOffset.UtcNow);
        }
    }
}
