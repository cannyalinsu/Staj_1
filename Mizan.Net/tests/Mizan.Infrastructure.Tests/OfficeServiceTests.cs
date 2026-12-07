using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Offices;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Büro ekibi: çalışan daveti, firma ataması, bürodan çıkarma ve bunların yalnız büro sahibine açık olması.
public class OfficeServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _clock = new(Now);

    private InviteService Invites() => new(postgres.CreateContext(), _clock);
    private OfficeService Offices() => new(postgres.CreateContext(), _clock);
    private CompanyService Companies() => new(postgres.CreateContext(), _clock);

    private sealed record World(Guid Owner, Guid Office, Guid Company, Guid Person, Guid OtherOwner, Guid OtherOffice);

    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var person = await NewUserAsync(db);
        var otherOwner = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        var other = Office.Create("Başka büro", otherOwner, Now);
        var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Balance, Now);
        db.Offices.AddRange(office, other);
        db.Companies.Add(company);
        await db.SaveChangesAsync(Ct);
        return new World(owner, office.Id, company.Id, person, otherOwner, other.Id);
    }

    private async Task<Guid> JoinAsStaffAsync(World w)
    {
        var invite = await Invites().CreateStaffAsync(w.Owner, w.Office, Ct);
        var joined = await Invites().JoinAnyAsync(w.Person, invite.Code, Ct);
        Assert.Equal(new JoinedInvite(InviteKind.Office, w.Office, "Büro"), joined);
        return w.Person;
    }

    [Fact]
    public async Task CalisanKoduylaKatilanBuroyaGirerAmaFirmaGormez()
    {
        var w = await SeedAsync();
        var staff = await JoinAsStaffAsync(w);

        Assert.True(await Companies().IsAdvisorAsync(staff, Ct));
        Assert.Empty(await Companies().ListAsync(staff, null, Ct));

        var team = Assert.Single(await Offices().TeamsAsync(w.Owner, Ct));
        var row = Assert.Single(team.Staff);
        Assert.Equal(staff, row.UserId);
        Assert.Equal(0, row.Companies);
        Assert.Equal(0, team.ActiveInvites);   // kullanılan kod sayılmaz
    }

    [Fact]
    public async Task AtananFirmayiGorurBurodanCikarilincaHepsiKalkar()
    {
        var w = await SeedAsync();
        var staff = await JoinAsStaffAsync(w);

        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: true, Ct);
        Assert.Equal(w.Company, Assert.Single(await Companies().ListAsync(staff, null, Ct)).Id);
        Assert.True(Assert.Single((await Offices().CompanyStaffAsync(w.Owner, w.Company, Ct))!).Assigned);

        await Offices().RemoveStaffAsync(w.Owner, w.Office, staff, Ct);

        Assert.Empty(await Companies().ListAsync(staff, null, Ct));
        Assert.False(await Companies().IsAdvisorAsync(staff, Ct));
        await using var db = postgres.CreateContext();
        Assert.False(await db.Companies.AnyAsync(c => c.Assignments.Any(a => a.UserId == staff), Ct));
    }

    [Fact]
    public async Task AtamaKaldirilincaFirmaGorunmez()
    {
        var w = await SeedAsync();
        var staff = await JoinAsStaffAsync(w);
        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: true, Ct);

        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: false, Ct);

        Assert.Empty(await Companies().ListAsync(staff, null, Ct));
        Assert.True(await Companies().IsAdvisorAsync(staff, Ct));   // büroda kalır
    }

    [Fact]
    public async Task EkibiYalnizBuroSahibiYonetir()
    {
        var w = await SeedAsync();
        var staff = await JoinAsStaffAsync(w);
        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: true, Ct);

        // Çalışan da, başka büronun sahibi de davet üretemez, atayamaz, çıkaramaz, listeyi göremez.
        foreach (var user in new[] { staff, w.OtherOwner })
        {
            await Assert.ThrowsAsync<OfficeNotFoundException>(() => Invites().CreateStaffAsync(user, w.Office, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Offices().SetAssignmentAsync(user, w.Company, user, assigned: true, Ct));
            await Assert.ThrowsAsync<OfficeNotFoundException>(() => Offices().RemoveStaffAsync(user, w.Office, staff, Ct));
            Assert.Null(await Offices().CompanyStaffAsync(user, w.Company, Ct));
            Assert.DoesNotContain(await Offices().TeamsAsync(user, Ct), t => t.Id == w.Office);
        }

        // Sahip kendini "çalışan" diye çıkaramaz, başka büronun kişisini bu firmaya atayamaz.
        await Assert.ThrowsAsync<DomainException>(() => Offices().RemoveStaffAsync(w.Owner, w.Office, w.Owner, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Offices().SetAssignmentAsync(w.Owner, w.Company, w.OtherOwner, assigned: true, Ct));

        Assert.Single(await Companies().ListAsync(staff, null, Ct));
        await Assert.ThrowsAsync<OfficeNotFoundException>(() => Invites().CreateStaffAsync(w.Owner, w.OtherOffice, Ct));
    }

    [Fact]
    public async Task OrtakKodAlaniFirmaDavetiniDeKabulEderGecersizKodAyniIleti()
    {
        var w = await SeedAsync();
        var invite = await Invites().CreateAsync(w.Owner, w.Company, Ct);

        var joined = await Invites().JoinAnyAsync(w.Person, invite.Code.ToLowerInvariant(), Ct);

        Assert.Equal(new JoinedInvite(InviteKind.Company, w.Company, "Firma"), joined);
        var ex = await Assert.ThrowsAsync<DomainException>(() => Invites().JoinAnyAsync(w.Person, "ABCDEFGHJK", Ct));
        Assert.Equal(CompanyInvite.InvalidMessage, ex.Message);
    }

    [Fact]
    public async Task CalisanKoduMobilKaydindaSayilmaz()
    {
        var w = await SeedAsync();
        var invite = await Invites().CreateStaffAsync(w.Owner, w.Office, Ct);

        Assert.False(await Invites().IsUsableAsync(invite.Code, Ct));
        Assert.True(await Invites().IsUsableAsync(invite.Code, Ct, staffToo: true));
        await Assert.ThrowsAsync<DomainException>(() => Invites().JoinAsync(w.Person, invite.Code, Ct));
    }

    [Fact]
    public async Task CalisanDavetiSayisiSinirli()
    {
        var w = await SeedAsync();
        for (var i = 0; i < InviteService.MaxActivePerOffice; i++) await Invites().CreateStaffAsync(w.Owner, w.Office, Ct);

        await Assert.ThrowsAsync<DomainException>(() => Invites().CreateStaffAsync(w.Owner, w.Office, Ct));
        Assert.Equal(InviteService.MaxActivePerOffice, Assert.Single(await Offices().TeamsAsync(w.Owner, Ct)).ActiveInvites);
    }

    [Fact]
    public async Task BuroUyesiFirmayaMukellefKoduylaGiremez()
    {
        var w = await SeedAsync();
        var staff = await JoinAsStaffAsync(w);
        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: true, Ct);

        // Çalışan kendi ürettiği kodla, sahip de kendi kodla firmaya mükellef olarak giremez.
        foreach (var user in new[] { staff, w.Owner })
        {
            var invite = await Invites().CreateAsync(user, w.Company, Ct);
            var ex = await Assert.ThrowsAsync<DomainException>(() => Invites().JoinAnyAsync(user, invite.Code, Ct));
            Assert.Equal(CompanyInvite.InvalidMessage, ex.Message);
            Assert.True(await Invites().IsUsableAsync(invite.Code, Ct));   // kod harcanmadı, mükellefe verilebilir
        }
        await using var db = postgres.CreateContext();
        Assert.False(await db.Companies.AnyAsync(c => c.Id == w.Company && c.Members.Any(), Ct));
    }

    [Fact]
    public async Task ErisimiKalkanCalisaninKullanilmamisKodlariSilinir()
    {
        var w = await SeedAsync();
        var staff = await JoinAsStaffAsync(w);
        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: true, Ct);
        var ownerCode = await Invites().CreateAsync(w.Owner, w.Company, Ct);

        var first = await Invites().CreateAsync(staff, w.Company, Ct);
        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: false, Ct);
        Assert.False(await Invites().IsUsableAsync(first.Code, Ct));

        await Offices().SetAssignmentAsync(w.Owner, w.Company, staff, assigned: true, Ct);
        var second = await Invites().CreateAsync(staff, w.Company, Ct);
        await Offices().RemoveStaffAsync(w.Owner, w.Office, staff, Ct);
        Assert.False(await Invites().IsUsableAsync(second.Code, Ct));

        Assert.True(await Invites().IsUsableAsync(ownerCode.Code, Ct));   // sahibin kodu kalır
    }
}
