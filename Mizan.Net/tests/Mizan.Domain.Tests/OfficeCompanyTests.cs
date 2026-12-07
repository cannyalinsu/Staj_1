using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;

namespace Mizan.Domain.Tests;

// Büro ve firma iş kuralları (veritabanı olmadan).
public class OfficeCompanyTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 7, 9, 0, 0, TimeSpan.Zero);
    private const string Vkn = "1234567890";

    [Fact]
    public void BuroyuAcanSahipOlur()
    {
        var owner = Guid.NewGuid();
        var office = Office.Create("  Yalınsu Müşavirlik ", owner, Now);

        Assert.Equal("Yalınsu Müşavirlik", office.Name);
        Assert.Equal(OfficeRole.Owner, office.RoleOf(owner));
    }

    [Fact]
    public void SonSahipCikarilamaz()
    {
        var owner = Guid.NewGuid();
        var office = Office.Create("Büro", owner, Now);

        Assert.Throws<DomainException>(() => office.RemoveMember(owner));

        var second = Guid.NewGuid();
        office.AddStaff(second);
        office.MakeOwner(second);
        office.RemoveMember(owner);
        Assert.Null(office.RoleOf(owner));
    }

    [Fact]
    public void AyniKisiIkiKezEklenemez()
    {
        var office = Office.Create("Büro", Guid.NewGuid(), Now);
        var staff = Guid.NewGuid();
        office.AddStaff(staff);

        Assert.Throws<DomainException>(() => office.AddStaff(staff));
    }

    [Theory]
    [InlineData("")]
    [InlineData("1234567891")] // kontrol hanesi yanlış
    [InlineData("1111111111")] // nihai tüketici yer tutucusu firmanın kendi numarası olamaz
    [InlineData("abc")]
    public void GecersizVergiNumarasiReddedilir(string taxId) =>
        Assert.Throws<DomainException>(() => Company.Create(null, "Firma", taxId, BookType.Balance, Now));

    [Fact]
    public void SahisFirmasiTcknIleAcilir()
    {
        var company = Company.Create(null, "Ahmet Yılmaz", " 10000000146 ", BookType.Business, Now);
        Assert.Equal("10000000146", company.TaxId);
    }

    [Fact]
    public void BosAdReddedilir() =>
        Assert.Throws<DomainException>(() => Company.Create(null, "   ", Vkn, BookType.Balance, Now));

    [Fact]
    public void YalnizBuroCalisaniAtanabilir()
    {
        var owner = Guid.NewGuid();
        var staff = Guid.NewGuid();
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        var company = Company.Create(office.Id, "Firma", Vkn, BookType.Balance, Now);

        Assert.Throws<DomainException>(() => company.AssignStaff(office, Guid.NewGuid())); // büroda değil
        Assert.Throws<DomainException>(() => company.AssignStaff(office, owner)); // sahip zaten görür

        company.AssignStaff(office, staff);
        Assert.Single(company.Assignments);
        Assert.Throws<DomainException>(() => company.AssignStaff(office, staff)); // ikinci kez
    }

    [Fact]
    public void BaskaBuronunCalisaniAtanamaz()
    {
        var ours = Office.Create("Bizim büro", Guid.NewGuid(), Now);
        var theirs = Office.Create("Öteki büro", Guid.NewGuid(), Now);
        var theirStaff = Guid.NewGuid();
        theirs.AddStaff(theirStaff);
        var company = Company.Create(ours.Id, "Firma", Vkn, BookType.Balance, Now);

        Assert.Throws<DomainException>(() => company.AssignStaff(theirs, theirStaff));
    }
}
