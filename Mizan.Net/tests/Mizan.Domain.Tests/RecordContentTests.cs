using Mizan.Domain.Records;

namespace Mizan.Domain.Tests;

// Mobil uygulamanın yan kayıt JSON'u (Asset/Employee/Move.toMap) web panelinde aynı okunur.
// Örnekler FisOkuma_app/test/models_test.dart'tan: jsonEncode çıktısı, bilinmeyen alan ("yeniAlan") dahil.
public class RecordContentTests
{
    private static readonly Guid Id = Guid.Parse("7d3a1f0e-2b4c-4d5e-8f60-718293a4b5c6");

    // 2026-02-01 00:00 Türkiye saati (telefonun DateTime(2026, 2, 1)'i) = 2026-01-31T21:00Z.
    private const long Feb1 = 1769893200000;

    [Fact]
    public void DemirbasOkunur()
    {
        var a = RecordContent.Asset(Id,
            $$"""{"companyId":"c1","name":"Bilgisayar","cost":30000.0,"date":{{Feb1}},"life":4,"method":"straight","docId":null,"yeniAlan":"v2"}""");

        Assert.Equal(new AssetEntry(Id, "Bilgisayar", 30000m, new DateOnly(2026, 2, 1), 4, DepreciationMethod.Straight), a);
        Assert.Equal(DepreciationMethod.Declining,
            RecordContent.Asset(Id, $$"""{"cost":1,"date":{{Feb1}},"life":5,"method":"declining"}""")!.Method);
    }

    [Fact]
    public void PersonelOkunurCikisTarihiVeTesvikIle()
    {
        var e = RecordContent.Employee(Id,
            $$"""{"companyId":"c1","name":"Ayşe","tckn":"10000000146","title":"Kasiyer","gross":40000.5,"start":{{Feb1}},"end":null,"incentive":"standard"}""");

        Assert.Equal(new EmployeeEntry(Id, "Ayşe", "10000000146", "Kasiyer", 40000.5m, new DateOnly(2026, 2, 1), null, Incentive.Standard), e);
        Assert.Equal(new DateOnly(2026, 2, 1),
            RecordContent.Employee(Id, $$"""{"start":0,"end":{{Feb1}}}""")!.End);
    }

    [Theory]
    [InlineData("\"incentive\":true,", Incentive.Manufacturing)]   // eski kayıt: true 5 puandı
    [InlineData("\"incentive\":false,", Incentive.None)]
    [InlineData("", Incentive.Manufacturing)]                      // alan yok: eski kayıt
    [InlineData("\"incentive\":\"none\",", Incentive.None)]
    [InlineData("\"incentive\":\"yeni-tur\",", Incentive.None)]
    public void EskiTesvikKaydiFlutterGibiOkunur(string field, Incentive expected) =>
        Assert.Equal(expected, RecordContent.Employee(Id, "{" + field + $"\"start\":{Feb1}}}")!.Incentive);

    [Fact]
    public void CariHareketOkunurVarsayilanlarFlutterGibi()
    {
        var m = RecordContent.Move(Id,
            $$"""{"companyId":"c1","kind":"payment","method":"cheque","partyName":"Çınar A.Ş.","partyTaxId":"1234567890","date":{{Feb1}},"amount":1500.25,"due":{{Feb1 + 86_400_000}},"ref":"Ç-12","status":"bounced","settledAt":null,"note":"iade"}""");

        Assert.Equal(new MoveEntry(Id, MoveKind.Payment, MoveMethod.Cheque, "Çınar A.Ş.", "1234567890", new DateOnly(2026, 2, 1),
            1500.25m, new DateOnly(2026, 2, 2), "Ç-12", PaperStatus.Bounced, null, "iade"), m);
        Assert.True(m!.IsPaper);

        // Yalnız tarih: tahsilat, banka, tutar 0, portföyde (Move.fromMap varsayılanları).
        var bare = RecordContent.Move(Id, $$"""{"date":{{Feb1}}}""")!;
        Assert.Equal((MoveKind.Collection, MoveMethod.Bank, 0m, PaperStatus.Open, false, (string?)null),
            (bare.Kind, bare.Method, bare.Amount, bare.Status, bare.IsPaper, bare.PartyTaxId));
    }

    [Fact]
    public void TutarKurusaYuvarlanirYarimYukari() =>
        Assert.Equal(10.13m, RecordContent.Move(Id, $$"""{"date":{{Feb1}},"amount":10.125}""")!.Amount);

    [Theory]
    [InlineData("""{"name":"Masa","cost":1,"life":5}""")]                          // tarih yok
    [InlineData("""{"name":"Masa","cost":"bin","date":0,"life":5}""")]             // tutar metin
    [InlineData("""{"name":"Masa","cost":1,"date":"2026-02-01","life":5}""")]      // tarih metin
    [InlineData("""{"cost":1,"date":1e300,"life":5}""")]                           // tarih aralık dışı
    [InlineData("""{"cost":1,"date":0,"life":1e300}""")]                           // ömür aralık dışı
    [InlineData("""{"cost":1000000000000.01,"date":0,"life":5}""")]         // tutar sınırın üstünde
    [InlineData("""{"cost":79228162514264337593543950335,"date":0,"life":5}""")] // decimal.MaxValue: toplam taşardı
    [InlineData("""[1,2]""")]
    [InlineData("""{"cost":1,""")]
    public void BozukDemirbasOkunamazIstisnaAtmaz(string json) => Assert.Null(RecordContent.Asset(Id, json));

    [Fact]
    public void BozukPersonelVeCariOkunamaz()
    {
        Assert.Null(RecordContent.Employee(Id, """{"name":"Ayşe","gross":1}"""));
        Assert.Null(RecordContent.Move(Id, """{"amount":5,"date":null}"""));
        Assert.Null(RecordContent.Employee(Id, """{"gross":-5e28,"start":0}"""));
        Assert.Null(RecordContent.Move(Id, """{"amount":"yüz","date":0}"""));
        Assert.Equal(1_000_000_000_000m, RecordContent.Move(Id, """{"amount":1000000000000,"date":0}""")!.Amount);
    }
}
