using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

public class InviteServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _clock = new(Now);

    private InviteService Service() => new(postgres.CreateContext(), _clock);

    private sealed record World(Guid Owner, Guid Staff, Guid Client, Guid Company, Guid Unassigned);

    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var client = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Balance, Now);
        var unassigned = Company.Create(office.Id, "Atanmamış", NewVkn(), BookType.Balance, Now);
        company.AssignStaff(office, staff);
        db.Offices.Add(office);
        db.Companies.AddRange(company, unassigned);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, client, company.Id, unassigned.Id);
    }

    private async Task<bool> IsMemberAsync(Guid companyId, Guid userId)
    {
        await using var db = postgres.CreateContext();
        return await db.Companies.AnyAsync(c => c.Id == companyId && c.Members.Any(m => m.UserId == userId), Ct);
    }

    [Fact]
    public async Task KodlaKatilanFirmaninMukellefiOlurKodBiter()
    {
        var w = await SeedAsync();
        var invite = await Service().CreateAsync(w.Staff, w.Company, Ct);

        Assert.Matches($"^[{CompanyInvite.Alphabet}]{{{CompanyInvite.CodeLength}}}$", invite.Code);
        Assert.Equal(Now + CompanyInvite.Lifetime, invite.ExpiresAt);

        // Telefonda küçük harf, boşluk ya da tireyle yazılabilir.
        var typed = $" {invite.Code[..4].ToLowerInvariant()}-{invite.Code[4..]} ";
        Assert.Equal(w.Company, await Service().JoinAsync(w.Client, typed, Ct));
        Assert.True(await IsMemberAsync(w.Company, w.Client));

        await using var db = postgres.CreateContext();
        var stranger = await NewUserAsync(db);
        var ex = await Assert.ThrowsAsync<DomainException>(() => Service().JoinAsync(stranger, invite.Code, Ct));
        Assert.Equal(CompanyInvite.InvalidMessage, ex.Message);
    }

    [Fact]
    public async Task KodVeritabanindaAcikYazilmaz()
    {
        var w = await SeedAsync();
        var invite = await Service().CreateAsync(w.Owner, w.Company, Ct);

        await using var db = postgres.CreateContext();
        var stored = await db.CompanyInvites.SingleAsync(i => i.CompanyId == w.Company, Ct);
        Assert.DoesNotContain(invite.Code, stored.CodeHash, StringComparison.OrdinalIgnoreCase);
        Assert.Equal(64, stored.CodeHash.Length);
    }

    [Fact]
    public async Task SuresiDolanKodGecersiz()
    {
        var w = await SeedAsync();
        var invite = await Service().CreateAsync(w.Owner, w.Company, Ct);

        _clock.Advance(CompanyInvite.Lifetime + TimeSpan.FromSeconds(1));

        Assert.False(await Service().IsUsableAsync(invite.Code, Ct));
        var ex = await Assert.ThrowsAsync<DomainException>(() => Service().JoinAsync(w.Client, invite.Code, Ct));
        Assert.Equal(CompanyInvite.InvalidMessage, ex.Message);
        Assert.False(await IsMemberAsync(w.Company, w.Client));
    }

    [Fact]
    public async Task OlmayanKodAyniIletiyiVerir()
    {
        var ex = await Assert.ThrowsAsync<DomainException>(() => Service().JoinAsync(Guid.CreateVersion7(), "ABCDEFGH", Ct));
        Assert.Equal(CompanyInvite.InvalidMessage, ex.Message);
    }

    [Fact]
    public async Task YalnizFirmaninMusaviriKodUretir()
    {
        var w = await SeedAsync();
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().CreateAsync(w.Staff, w.Unassigned, Ct));

        var code = (await Service().CreateAsync(w.Owner, w.Company, Ct)).Code;
        await Service().JoinAsync(w.Client, code, Ct);
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().CreateAsync(w.Client, w.Company, Ct));   // mükellef
    }

    [Fact]
    public async Task GecerliDavetSayisiSinirli()
    {
        var w = await SeedAsync();
        for (var i = 0; i < InviteService.MaxActivePerCompany; i++) await Service().CreateAsync(w.Owner, w.Company, Ct);

        await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Owner, w.Company, Ct));
    }

    [Fact]
    public async Task AyniKoduAyniAndaIkiKisiKullanamaz()
    {
        var w = await SeedAsync();
        var code = (await Service().CreateAsync(w.Owner, w.Company, Ct)).Code;
        await using var db = postgres.CreateContext();
        var other = await NewUserAsync(db);

        var results = await Task.WhenAll(
            Capture(() => Service().JoinAsync(w.Client, code, Ct)),
            Capture(() => Service().JoinAsync(other, code, Ct)));

        Assert.Single(results, r => r is null);
        Assert.Single(results, r => r == CompanyInvite.InvalidMessage);
        Assert.NotEqual(await IsMemberAsync(w.Company, w.Client), await IsMemberAsync(w.Company, other));
    }

    private static async Task<string?> Capture(Func<Task> action)
    {
        try
        {
            await action();
            return null;
        }
        catch (DomainException ex)
        {
            return ex.Message;
        }
    }
}
