using System.Globalization;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;
using Mizan.Domain.Offices;

namespace Mizan.Domain.Tests;

// Muhasebe programına aktarım. Yevmiye örnekleri Flutter test/export_test.dart'tan: iki sürüm aynı dosyayı vermeli.
// "Fiş aktarımı" biçimi yaygın bir programın Excel Veri Aktarımı ekranından tahmin edildi; kesin şablon gelince güncellenir.
public class ExportTests
{
    private static readonly DateTimeOffset Now = new(2026, 5, 1, 9, 0, 0, TimeSpan.FromHours(3));
    private static readonly Company Company = Company.Create(null, "Yılmaz Gıda", "1234567890", BookType.Balance, Now);
    private static readonly PostingConfig Config = new();

    private static Document Doc(int day, decimal gross, string? number = null, string party = "Selçuk Ecza",
        DocType type = DocType.EInvoice, int rate = 20, Direction direction = Direction.Purchase, Category category = Category.Other) =>
        Document.Create(Guid.Empty, Guid.CreateVersion7(), DocSource.Manual,
            new DocumentData(direction, type, party, "7420442321", null, number, null, null, new DateOnly(2026, 5, day),
                [VatLine.FromGross(rate, gross)], gross, Payment.Credit, category),
            new DateTimeOffset(2026, 5, day, 9, 0, 0, TimeSpan.FromHours(3)));

    private static List<string[]> Rows(string csv, string sep) =>
        [.. csv.Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => l.Split(sep))];

    private static decimal Num(string s) => decimal.Parse(s.Replace(',', '.'), CultureInfo.InvariantCulture);

    private static IReadOnlyList<string> Journal(IEnumerable<Document> docs, JournalLayout l) =>
        [.. JournalExport.Tables(docs, Company, Config, l).Select(t => t.ToCsv(l.Separator))];

    // --- fiş aktarımı biçimi (varsayılan) ---

    [Fact]
    public void BaslikSutunSirasiTarihVeTutarBicimi()
    {
        var f = Journal([Doc(9, 1234.5m, number: "G7K2022000101520")], JournalLayout.FisAktarim);
        var r = Rows(Assert.Single(f), ";");
        Assert.Equal(["Fiş No", "Fiş Tarihi", "Hesap Kodu", "Evrak No", "Evrak Tarihi", "Açıklama", "Borç", "Alacak", "Miktar", "Belge Türü"], r[0]);
        var first = r[1];
        Assert.Equal("1", first[0]);
        Assert.Equal("09.05.2026", first[1]);
        Assert.Equal("G7K2022000101520", first[3]);
        Assert.Equal("09.05.2026", first[4]);
        Assert.Equal("EF", first[9]);
        // Binlik ayırıcı yok, ondalık virgül; boş tutar 0,00 (zorunlu alan).
        var amounts = r.Skip(1).SelectMany(x => new[] { x[6], x[7] }).ToList();
        Assert.Contains("1234,50", amounts);
        Assert.Contains("0,00", amounts);
        Assert.All(amounts, a => Assert.Matches(@"^\d+,\d{2}$", a));
    }

    [Fact]
    public void HerFisteBorcAlacakEsitDosyaBasina50FisNumaraSurer()
    {
        var docs = Enumerable.Range(0, 120).Select(i => Doc(1 + i % 28, 100m + i, number: $"N{i}")).ToList();
        var f = Journal(docs, JournalLayout.FisAktarim);
        Assert.Equal(3, f.Count);
        var nos = new HashSet<string>();
        foreach (var file in f)
        {
            var body = Rows(file, ";").Skip(1).ToList();
            var byFis = body.GroupBy(x => $"{x[0]}|{x[1]}").ToList();
            Assert.True(byFis.Count <= 50);
            Assert.All(byFis, g => Assert.Equal(g.Sum(x => Num(x[6])), g.Sum(x => Num(x[7]))));
            nos.UnionWith(body.Select(x => x[0]));
        }
        Assert.Equal(120, nos.Count); // belge başına fiş, numaralar tekrar etmez
    }

    [Fact]
    public void GunlukFisAyniGunTekFis400SatiriAsincaYeniFis()
    {
        var day = JournalLayout.FisAktarim with { Group = FisGroup.Day };
        var two = Rows(Assert.Single(Journal([Doc(3, 50, number: "A"), Doc(3, 60, number: "B"), Doc(4, 70, number: "C")], day)), ";").Skip(1).ToList();
        Assert.Single(two.Where(x => x[1] == "03.05.2026").Select(x => x[0]).Distinct());
        Assert.Equal(2, two.Select(x => x[0]).Distinct().Count());

        var many = Rows(Assert.Single(Journal(Enumerable.Range(0, 200).Select(i => Doc(5, 10, number: $"M{i}")), day)), ";").Skip(1);
        var perFis = many.GroupBy(x => x[0]).Select(g => g.Count()).ToList();
        Assert.All(perFis, n => Assert.True(n <= 400));
        Assert.True(perFis.Count > 1);
    }

    // --- müşavirin ayarladığı biçim ---

    [Fact]
    public void SutunSecimiSiraBaslikAyracOndalikNoktaBasliksizBosTutar()
    {
        var l = JournalLayout.FisAktarim with
        {
            Columns = [new(JournalField.Account, "HESAP"), new(JournalField.Debit, "B"), new(JournalField.Credit, "A"), new(JournalField.FisDate, "T")],
            Separator = ",",
            DecimalComma = false,
            Header = false,
            ZeroBlank = true,
            DateSeparator = "/",
        };
        var r = Rows(Assert.Single(Journal([Doc(9, 120, number: "X")], l)), ",");
        Assert.All(r, x => Assert.Equal(4, x.Length));
        Assert.Equal("09/05/2026", r[0][3]); // başlık yok, ilk satır veri
        var amounts = r.SelectMany(x => new[] { x[1], x[2] }).ToList();
        Assert.Contains("120.00", amounts);
        Assert.Contains("", amounts);
    }

    [Fact]
    public void HesapKoduEslemeVeBelgeTuruKodlari()
    {
        var l = JournalLayout.FisAktarim with
        {
            AccountMap = new Dictionary<string, string> { ["191"] = "191.08", ["320"] = "320.01.001" },
            DocTypeCodes = new Dictionary<DocType, string> { [DocType.EInvoice] = "EFT" },
        };
        var r = Rows(Assert.Single(Journal([Doc(9, 120, number: "X")], l)), ";").Skip(1).ToList();
        var codes = r.Select(x => x[2]).ToHashSet();
        Assert.Contains("191.08", codes);
        Assert.Contains("320.01.001", codes);
        Assert.DoesNotContain("191", codes);
        Assert.All(r, x => Assert.Equal("EFT", x[9]));
    }

    [Fact]
    public void AyarJsonOlarakSaklanipGeriOkunurBozukDegerVarsayilanaDoner()
    {
        var l = JournalLayout.FisAktarim with
        {
            Separator = "\t",
            AccountMap = new Dictionary<string, string> { ["100"] = "100.01" },
            MaxFis = 30,
            Cp1254 = false,
        };
        Assert.Equal(l.Encode(), JournalLayout.Decode(l.Encode()).Encode());
        Assert.Equal(JournalLayout.FisAktarim.Encode(), JournalLayout.Decode("{bozuk").Encode());
        Assert.Equal(JournalLayout.FisAktarim.Encode(), JournalLayout.Decode(null).Encode());
    }

    [Fact]
    public void FlutterAyariOkunur()
    {
        // Flutter ExportLayout.toJson çıktısı (aynı alan adları).
        const string json = """
            {"columns":[["account","Hesap"],["debit","Borç"],["bilinmeyen","X"],["account","Tekrar"]],"separator":",",
             "decimalComma":false,"header":true,"zeroBlank":true,"dateSep":"/","group":"day","maxFis":0,"cp1254":false,
             "docTypeCodes":{"eInvoice":"EF","yok":"Z"},"accountMap":{"191":"191.08","770":"  "}}
            """;
        var l = JournalLayout.Decode(json);
        Assert.Equal([new(JournalField.Account, "Hesap"), new Column<JournalField>(JournalField.Debit, "Borç")], l.Columns);
        Assert.Equal(",", l.Separator);
        Assert.Equal(FisGroup.Day, l.Group);
        Assert.Equal("EF", Assert.Single(l.DocTypeCodes).Value);
        Assert.Equal("191.08", Assert.Single(l.AccountMap).Value);
    }

    [Theory]
    [InlineData("""{"separator":"|","dateSep":"x","maxFis":-1}""")]
    [InlineData("""{"columns":[["account",""]],"maxFis":"50"}""")]
    [InlineData("[]")]
    public void SinirDisiAyarVarsayilanaDoner(string json)
    {
        var l = JournalLayout.Decode(json);
        Assert.Equal(";", l.Separator);
        Assert.Equal(".", l.DateSeparator);
        Assert.Equal(50, l.MaxFis);
        Assert.Equal(JournalLayout.FisAktarim.Columns, l.Columns);
    }

    [Fact]
    public void FormulGibiBaslayanAciklamaEtkisizAyracIcerenHucreTirnakli()
    {
        var r = Assert.Single(Journal([Doc(9, 120, number: "X", party: "=HYPERLINK(\"x\");a")], JournalLayout.FisAktarim));
        Assert.Contains("\"'=HYPERLINK(\"\"x\"\");a", r, StringComparison.Ordinal);
    }

    [Fact]
    public void KarakterKodlamasi()
    {
        Assert.Equal([0xD0, 0xDC, 0xDE, 0xDD, 0xD6, 0xC7, 0xF0, 0xFC, 0xFE, 0xFD, 0xF6, 0xE7], Csv.Bytes("ĞÜŞİÖÇğüşıöç", cp1254: true));
        Assert.Equal([0x61, 0x80], Csv.Bytes("a€", cp1254: true));
        Assert.Equal([0x61, 0x3F], Csv.Bytes("a😀", cp1254: true));
        Assert.Equal([0xEF, 0xBB, 0xBF, 0x61], Csv.Bytes("a", cp1254: false));
    }

    [Fact]
    public void GenelYevmiyeBicimiEskiDosyaylaAyniSutunlar()
    {
        var r = Rows(Assert.Single(Journal([Doc(9, 120, number: "X")], JournalLayout.General)), ";");
        Assert.Equal(["Fiş Sıra", "Tarih", "Hesap Kodu", "Hesap Adı", "Açıklama", "Borç", "Alacak", "Belge Türü", "Belge No", "Karşı taraf VKN/TCKN"], r[0]);
        Assert.Equal("e-Fatura", r[1][7]);
    }

    [Fact]
    public void BelgeYoksaYalnizBaslik()
    {
        var t = Assert.Single(JournalExport.Tables([], Company, Config, JournalLayout.FisAktarim));
        Assert.Empty(t.Rows);
        Assert.NotNull(t.Header);
    }

    [Fact]
    public void TutarHucresiExceleSayiOlarakGider()
    {
        var t = Assert.Single(JournalExport.Tables([Doc(9, 1234.5m, number: "X")], Company, Config, JournalLayout.FisAktarim));
        var credit = t.Rows.Select(r => r[7]).Single(c => c.Text != "0,00");
        Assert.Equal("1234,50", credit.Text);
        Assert.Equal(1234.5m, credit.Number);
    }

    // --- fatura listesi ---

    [Fact]
    public void FaturaListesindeHerOranBirSatir()
    {
        var two = Document.Create(Guid.Empty, Guid.CreateVersion7(), DocSource.Manual,
            new DocumentData(Direction.Purchase, DocType.EArchive, "Moda Market", "2345678120", null, "ABC2026000000042", null, null,
                new DateOnly(2026, 5, 2), [new VatLine(1, 100m, 1m), new VatLine(20, 200m, 40m)], 341m, Payment.Card, Category.Market),
            Now);
        var noLines = Document.Create(Guid.Empty, Guid.CreateVersion7(), DocSource.Manual,
            new DocumentData(Direction.Sale, DocType.Invoice, "Ali Veli", null, null, "S-1", null, null,
                new DateOnly(2026, 5, 3), [], 500m, Payment.Cash, Category.Other),
            Now);

        var t = ListExports.Invoices([noLines, two], ListExports.InvoiceDefault);
        var csv = Rows(t.ToCsv(";"), ";");

        Assert.Equal("Fatura Tarihi", csv[0][0]);
        Assert.Equal(4, csv.Count);
        Assert.Equal(["02.05.2026", "ABC2026000000042", "e-Arşiv fatura", "Alış", "Moda Market", "2345678120", "1", "100,00", "1,00", "101,00", "", "Kart", "Market, mutfak"], csv[1]);
        Assert.Equal(["20", "200,00", "40,00", "240,00"], csv[2][6..10]);
        Assert.Equal(["03.05.2026", "S-1", "Fatura", "Satış", "Ali Veli", "", "", "", "", "", "", "Nakit", ""], csv[3]);
        Assert.Equal(20, t.Rows[1][6].Number);
    }

    [Theory]
    [InlineData("G7K2022000101520", "G7K", "2022000101520")]
    [InlineData("ABC2026000000042", "ABC", "2026000000042")]
    [InlineData("0045", "", "0045")]
    [InlineData("abc2026000000042", "", "abc2026000000042")]
    [InlineData(null, "", "")]
    public void BelgeNumarasiSeriVeSirayaAyrilir(string? number, string series, string sequence) =>
        Assert.Equal((series, sequence), ListExports.Split(number));

    // --- GİB İndirilecek KDV listesi ---

    [Fact]
    public void IndirilecekKdvListesiYalnizIndirilenKdvliAlislar()
    {
        var car = Company.Create(null, "Yılmaz Gıda", "1234567890", BookType.Balance, Now);
        car.Update("Yılmaz Gıda", "1234567890", BookType.Balance, hasCar: true, address: null, taxOffice: null);
        var docs = new[]
        {
            Doc(25, 1200m, number: "G7K2026000101520", party: "Selçuk Ecza"),
            Doc(10, 600m, number: "0045", party: "Akdeniz Petrol", type: DocType.Receipt, category: Category.Fuel),
            Doc(11, 500m, number: "S-1", direction: Direction.Sale),
            Doc(12, 100m, number: "K-0", rate: 0),
        };

        var t = ListExports.VatList(docs, car, Config, new DateOnly(2026, 5, 31), ListExports.VatListDefault);
        var csv = Rows(t.ToCsv(";"), ";");

        Assert.Equal(14, csv[0].Length);
        Assert.Equal("Toplam İndirilecek KDV Tutarı", csv[0][12]);
        Assert.Equal(3, csv.Count); // satış ve KDV'siz alış girmez
        Assert.Equal(["1", "10/05/2026", "", "0045", "Akdeniz Petrol", "7420442321", "Akaryakıt", "", "500,00", "100,00", "", "", "100,00", "2026/05"], csv[1]);
        Assert.Equal(["2", "25/05/2026", "G7K", "2026000101520"], csv[2][..4]);
        Assert.Equal("200,00", csv[2][12]);
    }

    [Fact]
    public void Haziran2024OncesindeYeniSutunlarBos()
    {
        var t = ListExports.VatList([Doc(9, 120m, number: "X")], Company, Config, new DateOnly(2024, 5, 1), ListExports.VatListDefault);
        Assert.Equal("", t.Rows[0][12].Text);
        Assert.Equal("2024/05", t.Rows[0][13].Text);
    }

    [Fact]
    public void BuyukAyarSessizceSilinmezReddedilir()
    {
        var office = Office.Create("Büro", Guid.CreateVersion7(), Now);
        var custom = ExportSettings.Default with { Journal = JournalLayout.FisAktarim with { MaxFis = 7 } };
        office.SetExports(custom);

        // Sınırdaki Türkçe başlıklar sığar (harfler kaçışsız yazılır).
        var turkish = new string('ğ', JournalLayout.HeaderMax);
        var big = custom with
        {
            Invoices = ListExports.InvoiceDefault with { Columns = [.. Enum.GetValues<InvoiceField>().Select(f => new Column<InvoiceField>(f, turkish))] },
            VatList = ListExports.VatListDefault with { Columns = [.. Enum.GetValues<VatListField>().Select(f => new Column<VatListField>(f, turkish))] },
        };
        office.SetExports(big);
        Assert.Equal(turkish, office.ExportLayouts.Invoices.Columns[0].Header);

        // Sınırı aşan ayar hata verir; eski ayar kalır.
        var huge = big with
        {
            Journal = big.Journal with
            {
                AccountMap = Enumerable.Range(0, 2_000).ToDictionary(i => $"{i:0000}.{new string('x', 20)}", _ => new string('y', 25)),
            },
        };
        Assert.Throws<DomainException>(() => office.SetExports(huge));
        Assert.Equal(turkish, office.ExportLayouts.Invoices.Columns[0].Header);
        Assert.Equal(7, office.ExportLayouts.Journal.MaxFis);
    }

    [Fact]
    public void AyarlarTekJsondaSaklanir()
    {
        var s = ExportSettings.Default with
        {
            Invoices = ListExports.InvoiceDefault with { Columns = [new(InvoiceField.Number, "No"), new(InvoiceField.Gross, "Tutar")], DecimalComma = false },
            VatList = ListExports.VatListDefault with { DateSeparator = "." },
        };
        var back = ExportSettings.Decode(s.Encode());
        Assert.Equal(s.Encode(), back.Encode());
        Assert.Equal(["No", "Tutar"], back.Invoices.Columns.Select(c => c.Header));
        Assert.Equal(ExportSettings.Default.Encode(), ExportSettings.Decode("{\"journal\":5}").Encode());
        Assert.Equal(ExportSettings.Default.Encode(), ExportSettings.Decode(new string('x', ExportSettings.JsonMax + 1)).Encode());
    }
}
