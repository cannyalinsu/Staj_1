using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Tests;

// Elle fiş kuralları (borç = alacak, satır ve hesap kodu), defterde yer alması, dönem kilidi.
public class ManualEntryTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 12, 9, 0, 0, TimeSpan.Zero);
    private static readonly Guid CompanyId = Guid.NewGuid();
    private static readonly Guid UserId = Guid.NewGuid();

    private static ManualEntry Entry(DateOnly date, params ManualLine[] lines) =>
        ManualEntry.Create(CompanyId, date, "Banka masrafı", lines, UserId, Now);

    private static ManualLine D(string account, decimal amount, string note = "") => new(account, amount, 0, note);
    private static ManualLine C(string account, decimal amount, string note = "") => new(account, 0, amount, note);
    private static ManualLine Empty() => new("", 0, 0, "");

    [Fact]
    public void DengeliFisKabulEdilirBosSatirlarAtilir()
    {
        var e = Entry(new DateOnly(2026, 11, 30), D(" 770 ", 100), Empty(), D("191", 20), C("102.01", 120, " Ziraat "), Empty());
        Assert.Equal(["770", "191", "102.01"], e.Lines.Select(l => l.Account));
        Assert.Equal("Ziraat", e.Lines[2].Note);
        Assert.Equal(120m, e.Total);
    }

    [Fact]
    public void BorcAlacagaEsitDegilseReddedilirFarkSoylenir()
    {
        var ex = Assert.Throws<DomainException>(() => Entry(new DateOnly(2026, 11, 30), D("770", 100), C("102", 90.5m)));
        Assert.Contains("fark 9,50", ex.Message, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData(100, 100)]   // aynı satırda borç ve alacak
    [InlineData(0, 0)]       // tutarsız dolu satır (hesap var)
    [InlineData(-5, 0)]
    [InlineData(10.001, 0)]  // kuruştan küçük
    public void SatirYalnizBorcYaDaYalnizAlacak(double debit, double credit)
    {
        var ex = Assert.Throws<DomainException>(() =>
            Entry(new DateOnly(2026, 11, 30), new ManualLine("770", (decimal)debit, (decimal)credit, ""), C("102", 100)));
        Assert.StartsWith("1. satır", ex.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void SatirNumarasiBosSatirlarSayilarakVerilir()
    {
        var ex = Assert.Throws<DomainException>(() => Entry(new DateOnly(2026, 11, 30), D("770", 100), Empty(), C("1x", 100)));
        Assert.StartsWith("3. satır", ex.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void TekSatirlikFisReddedilir() =>
        Assert.Throws<DomainException>(() => Entry(new DateOnly(2026, 11, 30), D("770", 100), Empty()));

    [Theory]
    [InlineData("100", true)]
    [InlineData("102.01", true)]
    [InlineData("320.01.005", true)]
    [InlineData("120.1.2.3", true)]
    [InlineData("12", false)]
    [InlineData("0100", false)]
    [InlineData("012", false)]
    [InlineData("100.", false)]
    [InlineData("100.123456", false)]
    [InlineData("1a0", false)]
    [InlineData("120.1.2.3.4", false)]
    public void HesapKoduDenetlenir(string account, bool ok)
    {
        var lines = new[] { D(account, 50), C("102", 50) };
        if (ok) Assert.Equal(account, ManualEntry.Validate(lines)[0].Account);
        else Assert.Throws<DomainException>(() => ManualEntry.Validate(lines));
    }

    [Fact]
    public void AciklamaZorunluTarihMakulOlmali()
    {
        Assert.Throws<DomainException>(() => ManualEntry.Create(CompanyId, new DateOnly(2026, 11, 30), "  ", [D("770", 1), C("102", 1)], UserId, Now));
        Assert.Throws<DomainException>(() => Entry(new DateOnly(1999, 12, 31), D("770", 1), C("102", 1)));
    }

    [Fact]
    public void DefterdeDonemIcindekiFisSatirlariYerAlirMizanDenk()
    {
        var company = Company.Create(null, "Firma", "1234567890", BookType.Balance, Now);
        var inside = Entry(new DateOnly(2026, 11, 30), D("770", 100), D("191", 20), C("102.01", 120));
        var outside = Entry(new DateOnly(2025, 12, 31), D("770", 5), C("100", 5));

        var journal = Ledger.Journal([], [], company, new PostingConfig(), new DateOnly(2026, 1, 1), new DateOnly(2026, 12, 31),
            manual: [inside, outside]);
        Assert.Equal(3, journal.Count);
        Assert.All(journal, l => Assert.Equal((inside.Id, "Fiş · Banka masrafı"), (l.ManualId!.Value, l.Text)));

        var trial = Ledger.TrialBalance(journal);
        Assert.Equal(trial.Sum(r => r.Debit), trial.Sum(r => r.Credit));
        Assert.Equal("Bankalar", trial.Single(r => r.Account == "102.01").Name);   // alt hesapta ana hesabın adı
    }

    [Fact]
    public void HesapAdiAltHesaptaAnaHesaptanBilinmeyendeKodun()
    {
        Assert.Equal("Kasa", Posting.NameOf("100"));
        Assert.Equal("Satıcılar", Posting.NameOf("320.01.005"));
        Assert.Equal("131", Posting.NameOf("131"));
        Assert.Equal("131.01", Posting.NameOf("131.01"));
    }

    [Fact]
    public void DonemKilidiAySonuOlurSinirGunuKilitli()
    {
        var company = Company.Create(null, "Firma", "1234567890", BookType.Balance, Now);
        Assert.False(company.IsLocked(new DateOnly(2000, 1, 1)));

        Assert.Throws<DomainException>(() => company.LockThrough(new DateOnly(2026, 10, 30)));
        company.LockThrough(new DateOnly(2026, 10, 31));
        Assert.True(company.IsLocked(new DateOnly(2026, 10, 31)));
        Assert.False(company.IsLocked(new DateOnly(2026, 11, 1)));

        company.LockThrough(new DateOnly(2024, 2, 29));   // artık yıl şubat sonu
        Assert.False(company.IsLocked(new DateOnly(2024, 3, 1)));
        company.LockThrough(null);
        Assert.False(company.IsLocked(new DateOnly(2024, 1, 1)));
    }
}
