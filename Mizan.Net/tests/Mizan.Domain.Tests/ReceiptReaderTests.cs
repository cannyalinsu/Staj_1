using System.Text.Json;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using Mizan.Tests.Shared;

namespace Mizan.Domain.Tests;

/// <summary>
/// Fiş metni örnekleri Flutter'dan: test/domain_test.dart 'fiş', test/real_ocr_test.dart, test/scenarios_test.dart
/// 'cihazda görülen OCR hataları' ve 'farklı fişler'. İki sürüm aynı sonucu vermeli.
/// </summary>
public sealed class ReceiptReaderTests
{
    private static ReadResult Parse(string text) => ReceiptReader.Parse(text, maxYear: 2027)!;

    private static decimal[][] Lines(ReadResult r) => [.. r.Lines.Select(l => new[] { l.Rate, l.Base, l.Vat })];

    private static readonly string Petrol = QrReaderTests.Vkn("681045329");
    private static readonly string Lokanta = QrReaderTests.Vkn("301228754");
    private static readonly string Eczane = QrReaderTests.Vkn("550731906");
    private static readonly string Kirtasiye = QrReaderTests.Vkn("412095387");
    private static readonly string Otopark = QrReaderTests.Vkn("199402618");

    [Fact]
    public void AlanlarVeOranlar()
    {
        var r = Parse("""
            KARDEŞLER MARKET
            ATATÜRK CAD. NO:5
            KADIKÖY V.D. 1234567890
            TARİH: 03.12.2026 SAAT: 14:22
            FİŞ NO: 0042
            EKMEK %1 *101,00
            DETERJAN %20 *120,00
            KALEM %10 *55,00
            TOPKDV *25,00
            TOPLAM *276,00
            KREDİ KARTI *276,00
            Z NO: 0123
            """);
        Assert.Equal("KARDEŞLER MARKET", r.PartyName);
        Assert.Equal("1234567890", r.PartyTaxId);
        Assert.Equal(new DateOnly(2026, 12, 3), r.Date);
        Assert.Equal("0042", r.Number);
        Assert.Equal("0123", r.ZNo);
        Assert.Equal(276m, r.Total);
        Assert.Equal([1, 10, 20], r.Lines.Select(l => l.Rate));
        Assert.Equal(Payment.Card, r.Payment);
        Assert.Equal(Category.Market, r.Category);
        Assert.Equal(DocSource.Ocr, r.Source);
        Assert.DoesNotContain("total", r.Uncertain);
    }

    [Fact]
    public void KalemsizFisteTekOranTahmini()
    {
        var r = Parse("YILDIZ PETROL\nTARIH 03.12.2026\nTOPKDV *400,00\nTOPLAM *2.400,00\nNAKIT");
        Assert.Equal(20, r.Lines.Single().Rate);
        Assert.Equal(2000m, r.Lines.Single().Base);
        Assert.Equal(Category.Fuel, r.Category);
        Assert.Equal(Payment.Cash, r.Payment);
    }

    [Fact]
    public void KontrolHanesiTutmayanVknYineDeGosterilir()
    {
        var r = Parse("A MARKET\nKADIKOY V.D. 4829157360\nTOPLAM *10,00");
        Assert.Equal("4829157360", r.PartyTaxId);
        Assert.Contains("taxId", r.Uncertain);
    }

    // Gerçek fiş fotoğraflarının cihazda ML Kit'ten çıkan ham metni (Wikimedia Commons, Category:Receipts_of_Turkey,
    // CC BY-SA 4.0; otopark: Cobija, Media Markt: Satirdan kahraman).
    private const string OtoparkOcr = """
        5AIMSUN SPOR KUL.DER.IKT.
        İSLTMESi.NERKEZ :SANSUN
        SPOR.KUL.TES.CANIK/SAM.
        SUBE :FUARIEI OTO.ALANI
        İLKADIM SAMSUN
        19 MAYIS VD:7420442321
        TARIH: 98/82/2816
        SAAT : 14:58
        FiŞ NO: B047
        0TOPARK HIZ %18 *4,98
        KDŲ *8,61
        TOP *4,98
        NAKİT *4,09
        KASIYER: SAMSUN SPOR
        Z NO:0964 EKÜ NO:8002
        ME RG 11824327
        """;

    private const string MediaMarktOcr = """
        MedloMark
        Media Markt Izmir Balçova
        ret Ltd. Si
        Media Markt Turkev Bahcelerarası Mah. Mithatpaşa Cad, AALIYE BAKANLIE
        No: 1442 Balcova/zmir
        Marmara Kur. V.D. 6130636884
        Mersis No: 4375873166221768
        Ticaret Sicil No: 616001 TCKN/KN:11111111111
        www.mediamarkt.comn.tr rlcaresl Baskanl 33
        35/35
        Tiürk i ya
        E-Arsiy Fatura
        Tar ihs 25.03.2012
        Sant: 13:18+ 22
        Fatura Tini : Sat !
        Sistem no: 17313 Kngn No 204
        Knsiver 7154 Cakmere Mnãnzn: TO12
        3370.1097741 A6 KARLOL ARI
        HAM.30593 PATCWR.C 12 15:99
        2:44
        15.99
        Digr: KART GPRS ODENESI 15:99
        2,44
        Net nnl deigri: 13:95
        Y/Dnhes TL Dnkgarndnuz Kr
        irsnliyg ygripe ggfar.
        Not : lade işlemleriniz için Fatura ile birlikte
        Kredi Kartı Slibinizi de yanınızda bulundurunuz.
        HSBC BANK A.Ş. TL KÜRESEL BANKACILIK MERKEZİ TR340012300888100338528200
        """;

    [Fact]
    public void OtoparkCizgiliSifirKdvIleOnarilir()
    {
        var r = Parse(OtoparkOcr);
        Assert.Equal("7420442321", r.PartyTaxId);
        Assert.Equal(new DateOnly(2016, 2, 8), r.Date);
        Assert.Equal(4.00m, r.Total);
        Assert.Equal([[18m, 3.39m, 0.61m]], Lines(r));
        Assert.Equal(Payment.Cash, r.Payment);
        Assert.Equal("0964", r.ZNo);
        Assert.Contains("date", r.Uncertain); // onarılan değeri kullanıcı görsün
        Assert.Contains("total", r.Uncertain);
    }

    [Fact]
    public void MediaMarktEtiketsizToplamVeIkiNoktaliVirgul()
    {
        var r = Parse(MediaMarktOcr);
        Assert.Equal("6130636884", r.PartyTaxId);
        Assert.Equal(15.99m, r.Total);
        Assert.Equal([[18m, 13.55m, 2.44m]], Lines(r));
        Assert.Equal(Payment.Card, r.Payment);
        Assert.Contains("total", r.Uncertain);
        Assert.Contains("lines", r.Uncertain);
    }

    [Fact]
    public void SaatTutarSanilmazGecerliDegerOnarilmaz()
    {
        var r = Parse("ABC MARKET\nV.D. 7420442321\nTARIH: 08/12/2026\nSAAT : 14:58\nEKMEK %1 *18,00\nTOPKDV *0,18\nTOPLAM *18,00\nNAKIT *20,00");
        Assert.Equal(new DateOnly(2026, 12, 8), r.Date);
        Assert.Equal(18.00m, r.Total);
        Assert.Equal(1, r.Lines.Single().Rate);
        Assert.DoesNotContain("total", r.Uncertain);
    }

    [Fact]
    public void TekHaneliSaatOranTahminineGirmez()
    {
        var r = Parse("ABC MARKET\nTARIH 08/12/2026 SAAT 9:05\nPOSET 1 AD 0,10\nKART *10,00");
        Assert.Equal(10.00m, r.Total);
        Assert.Empty(r.Lines); // 9:05 ve kalem satırındaki 0,10 KDV tutarı sayılmaz
    }

    [Fact]
    public void OranliKdvSatirlariToplamKdvSayilmaz()
    {
        var r = Parse("ABC MARKET\nEKMEK %8 *10,80\nSU %18 *4,00\nKDV*8 0,80\nKDV*18 0,61\nTOP *14,80");
        Assert.Equal(14.80m, r.Total);
        Assert.Equal([0.80m, 0.61m], r.Lines.Select(l => l.Vat));
        Assert.DoesNotContain("lines", r.Uncertain);
    }

    [Fact]
    public void AdetSatiriToplamiEzmez() => Assert.Equal(120.00m, Parse("ABC MARKET\nURUN %20 *120,00\nTOPLAM *120,00\nTOP 3 AD 45,00").Total);

    [Fact]
    public void ParaUstuVarsaNakitToplamSayilmaz() => Assert.Null(Parse("ABC MARKET\nNAKIT *200,00\nPARA UST0 *20,00").Total);

    [Theory]
    [InlineData("A\nSUMA PTU 11,59\nSUMA PLN 61,96\nPlatnosc Gotowka 61,96", "61.96")]
    [InlineData("A\nSUBTOTAL 67,43\nTAX 6,75\nTOTAL 74,18\nVISA 74,18", "74.18")]
    [InlineData("A\nSumme 23.50 EUR\nSUMME MWST 1,45\nBAR GEGEBEN: 23.50 EUR", "23.50")]
    [InlineData("A\nTOTAL: 4,82 $\nMONTANT DU: 4,82 $", "4.82")]
    [InlineData("A\nTOTAL (Qty 2.00 60,00\nTOTAL 61,00\nCASH 61,00", "61.00")]
    [InlineData("A\nMONTANT DU 45,00\nCARTE 45,00", "45.00")]
    public void YabanciToplamEtiketleri(string text, string total) => Assert.Equal(decimal.Parse(total, System.Globalization.CultureInfo.InvariantCulture), Parse(text).Total);

    [Fact]
    public void TekYerdeGecenToplamIsaretlenir()
    {
        var r = Parse("A\nGrandTotal: $3.07\nChange Due: $1.93");
        Assert.Equal(3.07m, r.Total);
        Assert.Contains("total", r.Uncertain);
        Assert.DoesNotContain("total", Parse("A\nSumme 23.50 EUR\nBAR GEGEBEN: 23.50 EUR").Uncertain);
    }

    [Theory]
    [InlineData("A\nTel : 05.46.41.24.18\n2021-09-23 20:27", "2021-09-23")]
    [InlineData("A\nMonday, April 12, 2010 7:22:28 PM", "2010-04-12")]
    [InlineData("A\nNOV10\"21 2:52PM", "2021-11-10")]
    [InlineData("A\nNOV1021 7:18PM", "2021-11-10")]
    [InlineData("A\n28.07. 2020 18:28:07 Kasa: 322", "2020-07-28")] // ayırıcıdan sonra boşluk
    [InlineData("A\n19 MAYIS VD:7420442321", null)]
    [InlineData("A\nMAY 2024 KAMPANYA", null)] // yalnız ay ve yıl gün sanılmaz
    [InlineData("A\n2026-09-31", null)] // takvimde olmayan gün sonraki aya kaymaz
    public void TarihBicimleri(string text, string? date) =>
        Assert.Equal(date is null ? null : DateOnly.Parse(date, System.Globalization.CultureInfo.InvariantCulture), Parse(text).Date);

    [Fact]
    public void IkiHaneliYilIsaretlenir()
    {
        var r = Parse("A\nDate : 28/01/26 Bill No. : 273");
        Assert.Equal(new DateOnly(2026, 1, 28), r.Date);
        Assert.Contains("date", r.Uncertain);
    }

    [Fact]
    public void KotuOkumadaKdvToplamdanBuyukseOnarilir()
    {
        var r = Parse("A\nTARIH : 08/02/2016\nOTOPARK HIZ x18 *4,90\nKDV *8.61\nTOP *4.98\nNAKIT *4,00");
        Assert.Equal(4.00m, r.Total); // 8/9 → 0 adayları: 4,00 ve 0,61 %18 ile tutar
        Assert.Contains("total", r.Uncertain);
        Assert.Contains("date", r.Uncertain);
    }

    [Fact]
    public void TakvimdeOlmayanGunIsaretlenir()
    {
        var r = Parse("A\nTARIH 29.02.2023\nTOPLAM 45,00\nNAKIT 45,00");
        Assert.NotEqual(new DateOnly(2023, 3, 1), r.Date);
        Assert.Contains("date", r.Uncertain);
    }

    [Fact]
    public void TarihinGunAyKismiToplamSayilmaz()
    {
        var r = Parse("FIS\nABC MARKET\n03.07.2020 14:32\nTOPLAM 3,07");
        Assert.Equal(3.07m, r.Total);
        Assert.Contains("total", r.Uncertain);
    }

    [Fact]
    public void OndaliktanSonraBoslukVeN0()
    {
        var r = Parse($"""
            ÖZTÜRK PETROL LTD.ŞTİ.
            ESENYURT V.D. {Petrol}
            TARİH:05/12/2026 SAAT:08:41
            FİS N0:0187
            MOTORİN %20 *2.169, 15
            TOPKDV *361, 53
            TOPLAM *2.169, 15
            NAKİT *2.200,00
            Z N0:0456
            """);
        Assert.Equal(2169.15m, r.Total);
        Assert.Equal("0187", r.Number);
        Assert.Equal("0456", r.ZNo);
        Assert.Equal(2169.15m, r.Lines.Single().Gross);
    }

    [Fact]
    public void EgikFisteEtiketVeTutarAyniSatira()
    {
        // Sol sütun etiketler, sağ sütun tutarlar; 3° döndürülmüş, sağ uç ~27px aşağıda.
        const double a = 3 * Math.PI / 180;
        OcrLine At(string t, double x, double y, double w) => new(t, x * Math.Cos(a) - y * Math.Sin(a), x * Math.Sin(a) + y * Math.Cos(a), 30, w, a);
        (string, string)[] rows = [("A4 KAĞIT %20", "*240,00"), ("KALEM %20", "*60,00"), ("TOPKDV", "*50,00"), ("TOPLAM", "*300,00")];
        var lines = new List<OcrLine>();
        for (var i = 0; i < rows.Length; i++)
        {
            lines.Add(At(rows[i].Item2, 640, 300.0 + i * 44, 130));
            lines.Add(At(rows[i].Item1, 120, 300.0 + i * 44, 200));
        }
        Assert.Equal(["A4 KAĞIT %20 *240,00", "KALEM %20 *60,00", "TOPKDV *50,00", "TOPLAM *300,00"], OcrRows.Join(lines).Split('\n'));
        // Eğim düzeltmesi olmasa tutarlar etiketlerinden ayrılırdı.
        var flat = OcrRows.Join([.. lines.Select(l => new OcrLine(l.Text, l.Cx, l.Cy, l.Height))]);
        Assert.NotEqual("A4 KAĞIT %20 *240,00", flat.Split('\n')[0]);
    }

    [Fact]
    public void AkaryakitLitreliKalemNakitParaUstu()
    {
        var r = Parse($"""
            ÖZTÜRK PETROL ÜRÜNLERİ LTD.ŞTİ.
            ESENYURT V.D. {Petrol}
            TARİH:05/12/2026 SAAT:08:41
            FİŞ NO:0187
            MOTORİN 45,20 LT X 47,99
            MOTORİN %20 *2.169,15
            TOPKDV *361,53
            TOPLAM *2.169,15
            NAKİT *2.200,00
            PARA ÜSTÜ *30,85
            Z NO:0456
            """);
        Assert.Equal(Petrol, r.PartyTaxId);
        Assert.Equal(new DateOnly(2026, 12, 5), r.Date);
        Assert.Equal("0187", r.Number);
        Assert.Equal("0456", r.ZNo);
        Assert.Equal(2169.15m, r.Total);
        Assert.Equal(20, r.Lines.Single().Rate);
        Assert.Equal(361.53m, r.Lines.Single().Vat);
        Assert.Equal(Payment.Cash, r.Payment);
        Assert.Equal(Category.Fuel, r.Category);
        Assert.Empty(r.Uncertain.Intersect(["total", "lines", "date", "taxId"]));
    }

    [Fact]
    public void LokantaIkiKalemAyniOran()
    {
        var r = Parse($"""
            LEZZET SOFRASI LOKANTASI
            KADIKÖY V.D.: {Lokanta}
            03.12.2026 13:05
            FİŞ NO 0021
            ADANA KEBAP %10 *450,00
            AYRAN %10 *60,00
            TOPKDV *46,36
            TOPLAM *510,00
            KREDİ KARTI
            """);
        Assert.Equal(10, r.Lines.Single().Rate);
        Assert.Equal(463.64m, r.Lines.Single().Base);
        Assert.Equal(510m, r.Total);
        Assert.Equal(Payment.Card, r.Payment);
        Assert.Equal(Category.Food, r.Category);
        Assert.DoesNotContain("total", r.Uncertain);
    }

    [Fact]
    public void EczaneUcOranOcrGurultusu()
    {
        var r = Parse($"""
            DENİZ ECZANESİ
            VKN {Eczane}
            TARİH 01-12-2026
            FİŞ NO: 0099
            İLAÇ %10 *32O,00
            VİTAMİN %20 *150,00
            KOLONYA %20 *55,00
            DİŞ MACUNU %20 *1.O0O,00
            TOPKDV *234,09
            TOPLAM *1.525,00
            BANKA KARTI
            """);
        Assert.Equal(new DateOnly(2026, 12, 1), r.Date);
        Assert.Equal(1525m, r.Total);
        Assert.Equal([10, 20], r.Lines.Select(l => l.Rate));
        Assert.Equal(1525m, r.Lines.Sum(l => l.Gross));
        Assert.DoesNotContain("total", r.Uncertain);
    }

    [Fact]
    public void KirtasiyeToplamKdvGenelToplamlaKarismaz()
    {
        var r = Parse($"""
            ÖZGÜR KIRTASİYE
            {Kirtasiye}
            02.12.2026
            FİŞ NO:0310
            A4 KAĞIT %20 *240,00
            KALEM %20 *60,00
            TOPLAM *300,00
            TOPLAM KDV *50,00
            KART
            """);
        Assert.Equal(300m, r.Total);
        Assert.Equal(50m, r.Lines.Single().Vat);
        Assert.Equal(Category.Office, r.Category);
        Assert.DoesNotContain("total", r.Uncertain);
    }

    [Fact]
    public void OtoparkKalemsizOranTopkdvden()
    {
        var r = Parse($"MERKEZ OTOPARK\nVD {Otopark}\n04.12.2026 18:20\nTOPKDV *25,00\nTOPLAM *150,00\nNAKİT");
        Assert.Equal(20, r.Lines.Single().Rate);
        Assert.Equal(125m, r.Lines.Single().Base);
        Assert.Equal(Category.Transport, r.Category);
        Assert.Contains("lines", r.Uncertain); // tahmin edilen oran kullanıcıya gösterilmeli
    }

    [Fact]
    public void BosMetinOkunmaz()
    {
        Assert.Null(ReceiptReader.Parse(null));
        Assert.Null(ReceiptReader.Parse(" \n "));
    }

    [Fact]
    public void BelgeyeSigmayanTutarOkunmamisSayilir()
    {
        var r = Parse("A\nTOPLAM *99999999999999999999999999,99\nTOPKDV *99999999999999999999999999,99");
        Assert.Null(r.Total);
    }

    [Fact]
    public void RastgeleMetinCokmez()
    {
        var rnd = new Random(7);
        const string alphabet = "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ0123456789 .,:*%/-\n";
        for (var i = 0; i < 2000; i++)
        {
            var s = new string([.. Enumerable.Range(0, rnd.Next(400)).Select(_ => alphabet[rnd.Next(alphabet.Length)])]);
            _ = ReceiptReader.Parse(s);
        }
    }

    /// <summary>
    /// Flutter test/dataset_test.dart ile aynı ölçüm: internetten toplanmış fişlerin cihazdaki ML Kit okuması
    /// (git dışı ocr.json) ve görsele bakılarak yazılmış beklenen değerler (manifest.json). Muhasebede en kötü sonuç,
    /// "emin değil" işareti olmadan yanlış değerdir: bu sayı 0 olmalı.
    /// </summary>
    [Fact]
    public void VeriSetiSessizYanlisYok()
    {
        var dir = ReceiptDataset.Folder;
        Assert.SkipWhen(dir is null || !File.Exists(Path.Combine(dir, "ocr.json")), "ocr.json yok (Flutter: integration_test/dataset_ocr_test.dart)");
        var ocr = JsonElement.Parse(File.ReadAllText(Path.Combine(dir!, "ocr.json"))).EnumerateArray()
            .ToDictionary(o => o.GetProperty("file").GetString()!);
        var score = ReceiptDataset.Score(file => ocr.TryGetValue(file, out var o) ? Read(o) : null, out var silent);
        Assert.Empty(silent);
        // Mandal: Flutter sürümüyle aynı; düşerse kırmızı.
        Assert.True(score["total"] >= 12, $"doğru toplam {score["total"]}");
        Assert.True(score["date"] >= 13, $"doğru tarih {score["date"]}");
    }

    /// <summary>Flutter ScanService.read ile aynı sıra: önce karekod, sonra yazı.</summary>
    private static ReadResult? Read(JsonElement o)
    {
        foreach (var q in o.GetProperty("qr").EnumerateArray())
            if (QrReader.Parse(q.GetString()) is { } r) return r;
        return ReceiptReader.Parse(o.GetProperty("rows").GetString(), 2027);
    }
}
