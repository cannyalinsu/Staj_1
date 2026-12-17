using System.Text.Json;
using Mizan.Domain.Records;

namespace Mizan.Domain.Tests;

// Web panelinde düzenlenen yan kayıt mobil modelin JSON'una yazılır: okuyucu aynı değeri geri verir, telefonun
// bilmediğimiz alanları ve web'in düzenlemediği docId korunur.
public class RecordWriterTests
{
    private static readonly Guid Id = Guid.Parse("7d3a1f0e-2b4c-4d5e-8f60-718293a4b5c6");
    private static readonly Guid Company = Guid.Parse("11111111-2222-3333-4444-555555555555");
    private const long Feb1 = 1769893200000; // 2026-02-01 00:00 Türkiye saati

    [Fact]
    public void TarihTelefonunGeceYarisiMilisaniyesi() => Assert.Equal(Feb1, RecordWriter.Ms(new DateOnly(2026, 2, 1)));

    [Fact]
    public void DemirbasYazilirOkunurBilinmeyenAlanVeBelgeKorunur()
    {
        const string before = """{"companyId":"x","name":"Eski","cost":1,"date":0,"life":2,"method":"straight","docId":"d9","yeniAlan":{"a":[1,2]}}""";
        var a = new AssetEntry(Id, " Bilgisayar ", 30000.555m, new DateOnly(2026, 2, 1), 4, DepreciationMethod.Declining);

        var json = RecordWriter.Asset(a, Company, before);

        Assert.Equal(a with { Name = "Bilgisayar", Cost = 30000.56m }, RecordContent.Asset(Id, json));
        using var doc = JsonDocument.Parse(json);
        Assert.Equal("d9", doc.RootElement.GetProperty("docId").GetString());
        Assert.Equal("[1,2]", doc.RootElement.GetProperty("yeniAlan").GetProperty("a").GetRawText());
        Assert.Equal(Company.ToString(), doc.RootElement.GetProperty("companyId").GetString());
        Assert.Equal(Feb1, doc.RootElement.GetProperty("date").GetInt64());
        Assert.Single(doc.RootElement.EnumerateObject(), p => p.Name == "name"); // üstüne yazıldı, çift alan yok
    }

    [Fact]
    public void PersonelYazilirOkunur()
    {
        var e = new EmployeeEntry(Id, "Ayşe", "10000000146", "Kasiyer", 40000.5m, new DateOnly(2026, 2, 1), new DateOnly(2026, 6, 30), Incentive.None);
        Assert.Equal(e, RecordContent.Employee(Id, RecordWriter.Employee(e, Company, null)));
        var open = e with { End = null, Incentive = Incentive.Manufacturing };
        Assert.Equal(open, RecordContent.Employee(Id, RecordWriter.Employee(open, Company, null)));
    }

    [Fact]
    public void CariYazilirOkunurCekDurumuYalnizCekteKalir()
    {
        var cheque = new MoveEntry(Id, MoveKind.Payment, MoveMethod.Cheque, "Tedarik AŞ", "1234567890", new DateOnly(2026, 2, 1), 5000m,
            new DateOnly(2026, 3, 1), "Ç-12", PaperStatus.Settled, new DateOnly(2026, 3, 2), "not");
        Assert.Equal(cheque, RecordContent.Move(Id, RecordWriter.Move(cheque, Company, null)));

        var bank = cheque with { Method = MoveMethod.Bank, PartyTaxId = " " };
        Assert.Equal(bank with { PartyTaxId = null, Status = PaperStatus.Open, SettledAt = null },
            RecordContent.Move(Id, RecordWriter.Move(bank, Company, null)));
    }

    [Theory]
    [InlineData("", 1000, 4)]          // ad boş
    [InlineData("PC", 0, 4)]           // maliyet sıfır
    [InlineData("PC", 1000, 0)]        // ömür sıfır
    [InlineData("PC", 1000, 51)]       // ömür çok uzun
    public void GecersizDemirbasReddedilir(string name, int cost, int life) =>
        Assert.Throws<DomainException>(() =>
            RecordWriter.Asset(new AssetEntry(Id, name, cost, new DateOnly(2026, 1, 1), life, DepreciationMethod.Straight), Company, null));

    [Fact]
    public void GecersizPersonelVeCariReddedilir()
    {
        var e = new EmployeeEntry(Id, "Ali", "", "", 1000m, new DateOnly(2026, 2, 1), null, Incentive.None);
        Assert.Throws<DomainException>(() => RecordWriter.Employee(e with { Tckn = "12345678901" }, Company, null));
        Assert.Throws<DomainException>(() => RecordWriter.Employee(e with { End = new DateOnly(2026, 1, 31) }, Company, null));
        Assert.Throws<DomainException>(() => RecordWriter.Employee(e with { Gross = -1 }, Company, null));

        var m = new MoveEntry(Id, MoveKind.Collection, MoveMethod.Bank, "Müşteri", null, new DateOnly(2026, 2, 1), 10m, null, "", PaperStatus.Open, null, "");
        Assert.Throws<DomainException>(() => RecordWriter.Move(m with { PartyName = " " }, Company, null));
        Assert.Throws<DomainException>(() => RecordWriter.Move(m with { Amount = 0 }, Company, null));
        Assert.Throws<DomainException>(() => RecordWriter.Move(m with { PartyTaxId = "123" }, Company, null));
        Assert.Throws<DomainException>(() => RecordWriter.Move(m with { Due = new DateOnly(2026, 1, 1) }, Company, null));
    }

    [Fact]
    public void BozukOncekiIcerikteYalnizYeniAlanlarYazilir()
    {
        var a = new AssetEntry(Id, "PC", 1000m, new DateOnly(2026, 1, 1), 4, DepreciationMethod.Straight);
        Assert.Equal(a, RecordContent.Asset(Id, RecordWriter.Asset(a, Company, "{bozuk")));
    }
}
