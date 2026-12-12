using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Records;

namespace Mizan.Domain.Tests;

// Yan kayıtlara dönem kilidi: kilitli döneme düşen amortisman, bordro ve cari satırı değişemez; ad ve açık dönem serbest.
public class RecordLockTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 12, 9, 0, 0, TimeSpan.Zero);
    private static readonly Company Company = Company.Create(null, "Firma", "1234567890", BookType.Balance, Now);
    private static readonly DateOnly Through = new(2026, 11, 30);
    private static readonly Guid Id = Guid.NewGuid();

    /// <summary>Telefonun tuttuğu biçim: Türkiye saatiyle gece yarısı, milisaniye.</summary>
    private static long Ms(int y, int m, int d) => new DateTimeOffset(y, m, d, 0, 0, 0, TimeSpan.FromHours(3)).ToUnixTimeMilliseconds();

    private static bool Changes(RecordKind kind, string? before, string? after) => RecordLock.Changes(Company, kind, Id, before, after, Through);

    private static string Asset(string name, decimal cost, long date) => $$"""{"name":"{{name}}","cost":{{cost}},"date":{{date}},"life":5,"method":"straight"}""";

    private static string Employee(string name, decimal gross, long? end = null) =>
        $$"""{"name":"{{name}}","tckn":"10000000146","gross":{{gross}},"start":{{Ms(2026, 1, 1)}},"end":{{(end is { } e ? e.ToString(System.Globalization.CultureInfo.InvariantCulture) : "null")}},"incentive":"none"}""";

    private static string Move(decimal amount, long date, string party = "Çınar A.Ş.", string method = "bank", string status = "open", long? settled = null,
        string? taxId = null) =>
        $$"""{"kind":"collection","method":"{{method}}","partyName":"{{party}}","partyTaxId":{{(taxId is null ? "null" : $"\"{taxId}\"")}},"date":{{date}},"amount":{{amount}},"status":"{{status}}","settledAt":{{(settled is { } s ? s.ToString(System.Globalization.CultureInfo.InvariantCulture) : "null")}}}""";

    [Fact]
    public void KilitliYilinAmortismaniDegismezAdDegisebilir()
    {
        var old = Asset("Bilgisayar", 10_000, Ms(2025, 3, 1));   // 31.12.2025 amortismanı kilitli
        Assert.NotEmpty(RecordLock.LockedLines(Company, RecordKind.Asset, Id, old, Through));
        Assert.True(Changes(RecordKind.Asset, old, Asset("Bilgisayar", 12_000, Ms(2025, 3, 1))));
        Assert.True(Changes(RecordKind.Asset, old, null));
        Assert.True(Changes(RecordKind.Asset, null, old));
        Assert.False(Changes(RecordKind.Asset, old, Asset("Dizüstü bilgisayar", 10_000, Ms(2025, 3, 1))));

        // Bu yıl alınan demirbaşın ilk amortismanı 31.12.2026: kilit dışında.
        var fresh = Asset("Masa", 5_000, Ms(2026, 6, 1));
        Assert.False(Changes(RecordKind.Asset, null, fresh));
        Assert.False(Changes(RecordKind.Asset, fresh, Asset("Masa", 6_000, Ms(2026, 6, 1))));
    }

    [Fact]
    public void KilitliAylarinBordrosuDegismezAcikAyDegisebilir()
    {
        var old = Employee("Ayşe", 40_000);
        Assert.True(Changes(RecordKind.Employee, old, Employee("Ayşe", 45_000)));
        Assert.True(Changes(RecordKind.Employee, old, Employee("Ayşe", 40_000, Ms(2026, 10, 31))));   // geçmişe çıkış
        Assert.False(Changes(RecordKind.Employee, old, Employee("Ayşe", 40_000, Ms(2026, 12, 15))));  // Aralık'ta çıkış
        Assert.False(Changes(RecordKind.Employee, old, Employee("Ayşe Yılmaz", 40_000)));
        Assert.True(Changes(RecordKind.Employee, old, old.Replace("10000000146", "10000000078", StringComparison.Ordinal)));   // muhtasar listesi
    }

    [Fact]
    public void KilitliDonemdekiCariHareketDegismezCekSonradanTahsilEdilir()
    {
        var old = Move(500, Ms(2026, 11, 10));
        Assert.True(Changes(RecordKind.Move, old, Move(550, Ms(2026, 11, 10))));
        Assert.True(Changes(RecordKind.Move, old, Move(500, Ms(2026, 12, 2))));    // kilitli dönemden çıkarmak da değişiklik
        Assert.True(Changes(RecordKind.Move, null, old));
        Assert.False(Changes(RecordKind.Move, null, Move(500, Ms(2026, 12, 2))));
        // Vergi nosuz harekette ad cari anahtarıdır: başka cariye geçirmek değişiklik; vergi nolu harekette ad serbest.
        Assert.True(Changes(RecordKind.Move, old, Move(500, Ms(2026, 11, 10), party: "Çınar Ticaret A.Ş.")));
        var withTax = Move(500, Ms(2026, 11, 10), taxId: "1234567890");
        Assert.False(Changes(RecordKind.Move, withTax, Move(500, Ms(2026, 11, 10), party: "Çınar Ticaret A.Ş.", taxId: "1234567890")));
        Assert.True(Changes(RecordKind.Move, withTax, Move(500, Ms(2026, 11, 10), taxId: "9876543210")));
        // Bankada "karşılıksız" yevmiyeyi değiştirmez ama hareketi cariden düşürür.
        Assert.True(Changes(RecordKind.Move, old, Move(500, Ms(2026, 11, 10), status: "bounced")));
        Assert.False(Changes(RecordKind.Move, Move(500, Ms(2026, 12, 2)), Move(500, Ms(2026, 12, 2), party: "Başka", status: "bounced")));

        var cheque = Move(1_000, Ms(2026, 10, 1), method: "cheque");
        Assert.False(Changes(RecordKind.Move, cheque, Move(1_000, Ms(2026, 10, 1), method: "cheque", status: "settled", settled: Ms(2026, 12, 5))));
        Assert.True(Changes(RecordKind.Move, cheque, Move(1_000, Ms(2026, 10, 1), method: "cheque", status: "settled", settled: Ms(2026, 11, 5))));
        // Kilitli dönemde alınan çekin Aralık'ta karşılıksız çıkması serbest (kendi tarihinde yevmiyeye girer).
        Assert.False(Changes(RecordKind.Move, cheque, Move(1_000, Ms(2026, 10, 1), method: "cheque", status: "bounced", settled: Ms(2026, 12, 5))));
    }

    [Fact]
    public void OkunamayanKayitSatirUretmez()
    {
        Assert.Empty(RecordLock.LockedLines(Company, RecordKind.Asset, Id, """{"name":"Masa"}""", Through));
        Assert.False(Changes(RecordKind.Employee, """{"name":"x"}""", """{"name":"y"}"""));
        // Okunur kaydı okunamaz içerikle ezmek kilitli satırları siler: reddedilir.
        Assert.True(Changes(RecordKind.Move, Move(500, Ms(2026, 11, 10)), """{"bozuk":true}"""));
    }
}
