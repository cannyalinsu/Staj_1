using Mizan.Domain.Companies;
using Mizan.Domain.Offices;

namespace Mizan.Domain.Tests;

// Beyan durum çizelgesi: hangi ayda hangi beyan var, son günü (vergi takvimiyle aynı kurallar, hafta sonu kayar).
public class FilingRulesTests
{
    [Fact]
    public void AylikBeyanlarVeDonemeOzgu()
    {
        Assert.Equal([FilingKind.Vat, FilingKind.Withholding, FilingKind.BaBs], FilingRules.KindsFor(new DateOnly(2026, 11, 1), BookType.Business));
        Assert.Equal([FilingKind.Vat, FilingKind.Withholding], FilingRules.KindsFor(new DateOnly(2026, 11, 1), BookType.Freelance));
        Assert.Contains(FilingKind.Provisional, FilingRules.KindsFor(new DateOnly(2026, 9, 1), BookType.Balance));
        Assert.DoesNotContain(FilingKind.Provisional, FilingRules.KindsFor(new DateOnly(2026, 12, 1), BookType.Balance)); // 4. dönem yok
        Assert.Contains(FilingKind.Annual, FilingRules.KindsFor(new DateOnly(2026, 12, 1), BookType.Freelance));
    }

    [Theory]
    [InlineData(FilingKind.Vat, 2026, 11, BookType.Balance, "2026-12-28")]
    [InlineData(FilingKind.Withholding, 2026, 11, BookType.Balance, "2026-12-28")]  // 26 Aralık Cumartesi → Pazartesi
    [InlineData(FilingKind.BaBs, 2026, 11, BookType.Balance, "2026-12-31")]
    [InlineData(FilingKind.Provisional, 2026, 9, BookType.Balance, "2026-11-17")]
    [InlineData(FilingKind.Provisional, 2026, 3, BookType.Balance, "2026-05-18")]   // 17 Mayıs Pazar
    [InlineData(FilingKind.Annual, 2026, 12, BookType.Balance, "2027-04-30")]
    [InlineData(FilingKind.Annual, 2026, 12, BookType.Business, "2027-03-31")]
    public void SonGun(FilingKind kind, int year, int month, BookType book, string due) =>
        Assert.Equal(DateOnly.Parse(due, System.Globalization.CultureInfo.InvariantCulture), FilingRules.Due(kind, new DateOnly(year, month, 1), book));

    [Fact]
    public void VerildiGunsuzVeDonemdenOnceOlamaz()
    {
        var f = Filing.Create(Guid.NewGuid(), FilingKind.Vat, new DateOnly(2026, 11, 15), Guid.NewGuid(), DateTimeOffset.UnixEpoch);
        Assert.Equal(new DateOnly(2026, 11, 1), f.Period);
        Assert.Throws<DomainException>(() => f.Set(FilingState.Filed, null, null, Guid.NewGuid(), DateTimeOffset.UnixEpoch));
        Assert.Throws<DomainException>(() => f.Set(FilingState.Filed, new DateOnly(2026, 10, 31), null, Guid.NewGuid(), DateTimeOffset.UnixEpoch));
        f.Set(FilingState.NotRequired, new DateOnly(2026, 12, 1), " sınır altı ", Guid.NewGuid(), DateTimeOffset.UnixEpoch);
        Assert.Equal((FilingState.NotRequired, (DateOnly?)null, "sınır altı"), (f.State, f.FiledOn, f.Note));
    }

    [Fact]
    public void UcretBakiyesiTahakkukEksiTahsilat()
    {
        var c = Guid.NewGuid();
        FeeEntry[] e =
        [
            FeeEntry.Create(c, FeeKind.Charge, new DateOnly(2026, 11, 30), 5000m, null, c, DateTimeOffset.UnixEpoch, new DateOnly(2026, 11, 9)),
            FeeEntry.Create(c, FeeKind.Payment, new DateOnly(2026, 12, 2), 1234.565m, "Havale", c, DateTimeOffset.UnixEpoch),
        ];
        Assert.Equal(new DateOnly(2026, 11, 1), e[0].Period);
        Assert.Equal(3765.43m, FeeEntry.Balance(e));
        Assert.Throws<DomainException>(() => FeeEntry.Create(c, FeeKind.Payment, new DateOnly(2026, 12, 2), 0m, null, c, DateTimeOffset.UnixEpoch));
        Assert.Throws<DomainException>(() => ClientFee.Create(c, -1m, new DateOnly(2026, 1, 1)));
    }
}
