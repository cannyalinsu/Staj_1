using Mizan.Domain.Banking;
using Mizan.Domain.Books;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Tests;

// Banka ekstresi: başlık tanıma, Türkçe tutar/tarih, borç-alacak sütunları, tekrar tanıma, fiş satırları, karşı hesap önerisi.
public class BankStatementTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 12, 9, 0, 0, TimeSpan.Zero);

    private static List<SheetRow> Sheet(params string[][] rows) => [.. rows.Select((r, i) => new SheetRow(i + 1, r))];

    [Fact]
    public void BaslikUsttekiBilgiSatirlarindanSonraBulunurAyriBorcAlacakOkunur()
    {
        var parse = StatementTable.Parse(Sheet(
            ["ÖRNEK BANKASI A.Ş. HESAP HAREKETLERİ"],
            ["Hesap No:", "TR12 0000 1234"],
            [],
            ["İşlem Tarihi", "Valör", "Açıklama", "Borç", "Alacak", "Bakiye"],
            ["Devreden bakiye", "", "", "", "", "10.000,00"],
            ["01.11.2026 14:32", "01.11.2026", "EFT ÜCRETİ  5874", "8,50", "", "9.991,50"],
            ["03.11.2026", "03.11.2026", "GELEN EFT ABC LTD ŞTİ FT 2026/14", "", "12.000,00", "21.991,50"],
            ["03.11.2026", "", "hatalı", "1,00", "2,00", ""],
            ["32.11.2026", "", "tarihi bozuk", "1,00", "", ""],
            ["", "", "Toplam", "8,50", "12.000,00", ""]));

        Assert.Equal(
            [
                new StatementRow(6, new DateOnly(2026, 11, 1), "EFT ÜCRETİ 5874", -8.50m, 9991.50m),
                new StatementRow(7, new DateOnly(2026, 11, 3), "GELEN EFT ABC LTD ŞTİ FT 2026/14", 12000m, 21991.50m),
            ],
            parse.Rows);
        Assert.Equal([new StatementProblem(8, "satırda hem borç hem alacak var"), new StatementProblem(9, "tarih okunamadı (32.11.2026)")],
            parse.Problems);
    }

    [Fact]
    public void TekTutarSutunuIsaretliYaDaBAGostergeli()
    {
        var signed = StatementTable.Parse(Sheet(["Tarih", "Açıklama", "Tutar"], ["2026-11-05", "POS SATIŞ", "1.250,40"], ["05/11/2026", "KİRA", "-15.000,00 TL"]));
        Assert.Equal([1250.40m, -15000m], signed.Rows.Select(r => r.Amount));

        var flagged = StatementTable.Parse(Sheet(["Tarih", "Açıklama", "İşlem Tutarı", "B/A"], ["05.11.2026", "KİRA", "15.000,00", "B"], ["06.11.2026", "TAHSİLAT", "500", "A"]));
        Assert.Equal([-15000m, 500m], flagged.Rows.Select(r => r.Amount));
    }

    [Fact]
    public void BaslikYoksaAnlasilirHata()
    {
        var ex = Assert.Throws<DomainException>(() => StatementTable.Parse(Sheet(["a", "b"], ["1", "2"])));
        Assert.Contains("başlık satırı bulunamadı", ex.Message, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("1.234,56", "1234.56")]
    [InlineData("-1.234,56", "-1234.56")]
    [InlineData("1.234,56-", "-1234.56")]
    [InlineData("(250,00)", "-250")]
    [InlineData("1.234", "1234")]
    [InlineData("1234.5", "1234.5")]
    [InlineData("1,234.56", "1234.56")]
    [InlineData("₺ 99,90", "99.90")]
    [InlineData("12,5 TRY", "12.5")]
    public void TutarTurkceOncelikliOkunur(string text, string expected)
    {
        Assert.True(StatementTable.TryAmount(text, out var amount));
        Assert.Equal(decimal.Parse(expected, System.Globalization.CultureInfo.InvariantCulture), amount);
    }

    [Theory]
    [InlineData("")]
    [InlineData("abc")]
    [InlineData("1.2.3,4,5")]
    [InlineData("--")]
    public void BozukTutarOkunmaz(string text) => Assert.False(StatementTable.TryAmount(text, out _));

    [Theory]
    [InlineData("01.11.2026", 2026, 11, 1)]
    [InlineData("1.11.2026 09:15:00", 2026, 11, 1)]
    [InlineData("2026-11-01T00:00:00", 2026, 11, 1)]
    [InlineData("46327", 2026, 11, 1)]       // Excel seri numarası
    [InlineData("46327,5", 2026, 11, 1)]
    public void TarihBicimleri(string text, int y, int m, int d)
    {
        Assert.True(StatementTable.TryDate(text, out var date));
        Assert.Equal(new DateOnly(y, m, d), date);
    }

    [Theory]
    [InlineData("01.13.2026")]
    [InlineData("01.01.1999")]
    [InlineData("123")]
    public void BozukTarihOkunmaz(string text) => Assert.False(StatementTable.TryDate(text, out _));

    [Fact]
    public void KurustanKucukVeCokBuyukTutarReddedilir()
    {
        var parse = StatementTable.Parse(Sheet(["Tarih", "Açıklama", "Tutar"], ["01.11.2026", "a", "1,005"], ["01.11.2026", "b", "1.000.000.000.000,00"]));
        Assert.Empty(parse.Rows);
        Assert.Equal(["tutar kuruştan küçük basamak içeriyor", "tutar çok büyük"], parse.Problems.Select(p => p.Reason));
    }

    [Fact]
    public void AciklamaTemizlenirUzunsaKesilir()
    {
        Assert.Equal("a b c", StatementTable.Description(" a\t b\r\n\u0001c "));
        Assert.Equal("(açıklamasız)", StatementTable.Description("   "));
        Assert.Equal(ManualEntry.DescriptionMax, StatementTable.Description(new string('x', 900)).Length);
    }

    private static BankStatement Statement(string account = "102.01") => BankStatement.Create(Guid.NewGuid(), account, @"C:\x\kasim.csv", Guid.NewGuid(), Now);

    [Fact]
    public void AyniHareketlerSiraIleAyrilirOrtusenEkstredeAyniParmakIzi()
    {
        var fee = new StatementRow(1, new DateOnly(2026, 11, 1), "EFT ÜCRETİ", -8.5m, null);
        var first = BankLine.FromStatement(Statement(), [fee, fee with { Number = 2 }], Now);
        var second = BankLine.FromStatement(Statement(), [fee with { Number = 9 }, fee with { Number = 10 }, fee with { Number = 11 }], Now);

        Assert.NotEqual(first[0].Fingerprint, first[1].Fingerprint);
        Assert.Equal(first.Select(l => l.Fingerprint), second.Take(2).Select(l => l.Fingerprint));
        Assert.DoesNotContain(second[2].Fingerprint, first.Select(l => l.Fingerprint));
        // Başka banka hesabındaki aynı hareket ayrıdır.
        Assert.NotEqual(first[0].Fingerprint, BankLine.FromStatement(Statement("102.02"), [fee], Now)[0].Fingerprint);
        Assert.Equal("kasim.csv", Statement().FileName);
    }

    [Fact]
    public void GirisVeCikisFisSatirlari()
    {
        var lines = BankLine.FromStatement(Statement(),
            [new(1, new DateOnly(2026, 11, 3), "GELEN EFT", 12000m, null), new(2, new DateOnly(2026, 11, 4), "KİRA", -15000m, null)], Now);

        Assert.Equal([new ManualLine("102.01", 12000m, 0, ""), new ManualLine("120", 0, 12000m, "ABC")], lines[0].Lines("120", "ABC"));
        Assert.Equal([new ManualLine("770", 15000m, 0, ""), new ManualLine("102.01", 0, 15000m, "")], lines[1].Lines(" 770 "));
        Assert.Throws<DomainException>(() => lines[0].Lines("12"));
        Assert.Throws<DomainException>(() => lines[0].Lines("102.01"));
    }

    [Fact]
    public void DurumGecisleri()
    {
        var line = BankLine.FromStatement(Statement(), [new(1, new DateOnly(2026, 11, 3), "x", 10m, null)], Now)[0];
        var entry = Guid.NewGuid();
        line.MarkPosted(entry, "120", null, Now);
        Assert.Equal((BankLineStatus.Posted, entry, "120"), (line.Status, line.ManualEntryId, line.CounterAccount));
        Assert.Throws<DomainException>(() => line.Ignore(null, Now));
        line.Reopen(Now);
        Assert.Equal((BankLineStatus.Pending, (Guid?)null, (string?)null), (line.Status, line.ManualEntryId, line.CounterAccount));
        line.Ignore(null, Now);
        Assert.Throws<DomainException>(() => line.MarkPosted(entry, "120", null, Now));
    }

    [Theory]
    [InlineData("102")]
    [InlineData("102.01")]
    [InlineData("102.01.003")]
    public void BankaHesabiGecerli(string account) => Assert.Equal(account, BankLine.CheckAccount($" {account} "));

    [Theory]
    [InlineData("100")]
    [InlineData("1020")]
    [InlineData("102.")]
    [InlineData("")]
    public void BankaHesabiGecersiz(string account) => Assert.Throws<DomainException>(() => BankLine.CheckAccount(account));

    // ---- Öneri ----

    private static readonly Guid DocA = Guid.NewGuid();
    private static readonly Guid DocB = Guid.NewGuid();

    private static DocumentCandidate Doc(Guid id, decimal total, bool sale, Payment payment, DateOnly day, string? party = null, string? vkn = null, string? no = null) =>
        new(id, day, total, sale, payment, party, vkn, no);

    private static BankMatcher Matcher(IEnumerable<DocumentCandidate> docs, Dictionary<string, string>? learned = null) =>
        new(docs, learned ?? [], new PostingConfig(CardAccount: "300"));

    [Fact]
    public void VeresiyeSatisTahsilatiBelgeyeBaglanir()
    {
        var m = Matcher([Doc(DocA, 12000m, true, Payment.Credit, new DateOnly(2026, 10, 20), "ABC Ltd Şti")]);
        var s = m.Suggest(new DateOnly(2026, 11, 3), "GELEN EFT ABC LTD STI", 12000m);
        Assert.Equal((SuggestionKind.Document, "120", (Guid?)DocA, true), (s.Kind, s.Account, s.DocumentId, s.Sure));
        // Aynı belge ikinci harekete verilmez.
        Assert.Equal(SuggestionKind.None, m.Suggest(new DateOnly(2026, 11, 4), "GELEN EFT ABC LTD STI", 12000m).Kind);
    }

    [Fact]
    public void BankadanOdenmisBelgeYoksayilmaliCiftKayitOlmaz()
    {
        var m = Matcher([Doc(DocA, 15000m, false, Payment.Bank, new DateOnly(2026, 11, 4), "Ev Sahibi")]);
        var s = m.Suggest(new DateOnly(2026, 11, 4), "KİRA ÖDEMESİ", -15000m);
        Assert.Equal((SuggestionKind.AlreadyPosted, (string?)null, (Guid?)DocA), (s.Kind, s.Account, s.DocumentId));
    }

    [Fact]
    public void AyniTutardaVknTutanBelgeSecilirYoksaEnYakinTarihEminDegil()
    {
        var docs = new[]
        {
            Doc(DocA, 500m, false, Payment.Credit, new DateOnly(2026, 11, 1), "Birinci", "1111111111"),
            Doc(DocB, 500m, false, Payment.Credit, new DateOnly(2026, 10, 1), "İkinci", "2222222222"),
        };
        var byVkn = Matcher(docs).Suggest(new DateOnly(2026, 11, 2), "GIDEN EFT 2222222222", -500m);
        Assert.Equal((DocB, true), (byVkn.DocumentId!.Value, byVkn.Sure));

        var nearest = Matcher(docs).Suggest(new DateOnly(2026, 11, 2), "GIDEN EFT", -500m);
        Assert.Equal((DocA, false), (nearest.DocumentId!.Value, nearest.Sure));
    }

    [Fact]
    public void YonTutarVeTarihAraligiDisindakiBelgeEslesmez()
    {
        var day = new DateOnly(2026, 11, 1);
        var m = Matcher(
        [
            Doc(DocA, 500m, true, Payment.Credit, day),                                  // satış ama çıkış
            Doc(DocB, 500.01m, false, Payment.Credit, day),                              // tutar farklı
            Doc(Guid.NewGuid(), 500m, false, Payment.Credit, day.AddDays(BankMatcher.DaysBefore + 1)),  // hareketten çok sonra
            Doc(Guid.NewGuid(), 500m, false, Payment.Cash, day),                         // nakit: bankayla ilgisiz
        ]);
        Assert.Equal(SuggestionKind.None, m.Suggest(day, "ÖDEME", -500m).Kind);
    }

    [Fact]
    public void OncekiIslemeAnahtarKelimedenOnceGelir()
    {
        var learned = new Dictionary<string, string> { [BankMatcher.Stem("HAVALE ÜCRETİ 123")] = "780" };
        var s = Matcher([], learned).Suggest(new DateOnly(2026, 11, 1), "HAVALE ÜCRETİ 98765", -5m);
        Assert.Equal((SuggestionKind.Learned, "780", true), (s.Kind, s.Account, s.Sure));
        Assert.Equal("HAVALE UCRETI", BankMatcher.Stem("HAVALE ÜCRETİ 98765"));
    }

    [Theory]
    [InlineData("EFT ÜCRETİ", -8.5, "770")]
    [InlineData("SGK PRİM ÖDEMESİ", -9000, "361")]
    [InlineData("KASIM MAAŞ ÖDEMESİ", -50000, "335")]
    [InlineData("GİB KDV TAHSİLATI", -3000, "360")]
    [InlineData("KREDİ KARTI ÖDEMESİ", -4000, "300")]
    [InlineData("POS BLOKE ÇÖZÜM", 7000, "108")]
    [InlineData("MEVDUAT FAİZİ", 120, "642")]
    public void AnahtarKelimeOnerisi(string description, double amount, string account)
    {
        var s = Matcher([]).Suggest(new DateOnly(2026, 11, 1), description, (decimal)amount);
        Assert.Equal((SuggestionKind.Keyword, account, false), (s.Kind, s.Account, s.Sure));
    }

    [Fact]
    public void KelimeParcasiTutmaz() =>
        Assert.Equal(SuggestionKind.None, Matcher([]).Suggest(new DateOnly(2026, 11, 1), "GIBIDEN POSTA", 10m).Kind);
}
