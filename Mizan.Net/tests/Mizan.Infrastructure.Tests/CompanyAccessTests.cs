using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Tests;

// Kiracı ayrımı: CompanyAccess.VisibleTo gerçek PostgreSQL'de doğru SQL'e çevriliyor mu.
// Her test kendi kullanıcı ve bürolarını açar; ortak veritabanında birbirini etkilemez.
public class CompanyAccessTests(PostgresFixture postgres)
{
    private static readonly DateTimeOffset Now = new(2026, 12, 7, 9, 0, 0, TimeSpan.Zero);
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private async Task<List<string>> VisibleNamesAsync(Guid userId)
    {
        await using var db = postgres.CreateContext();
        return await db.Companies.Where(CompanyAccess.VisibleTo(userId)).Select(c => c.Name).OrderBy(n => n).ToListAsync(Ct);
    }

    private sealed record World(Guid Owner, Guid Staff, Guid Client, Guid Stranger, Office Office);

    /// <summary>Bir büro: sahip, çalışan (yalnız A'ya atanmış), A ve B firmaları, B'nin mükellefi; ayrıca yabancı bir büro.</summary>
    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await TestData.NewUserAsync(db);
        var staff = await TestData.NewUserAsync(db);
        var client = await TestData.NewUserAsync(db);
        var stranger = await TestData.NewUserAsync(db);

        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        var a = Company.Create(office.Id, "A", TestData.NewVkn(), BookType.Balance, Now);
        var b = Company.Create(office.Id, "B", TestData.NewVkn(), BookType.Balance, Now);
        a.AssignStaff(office, staff);
        b.AddMember(client);

        var foreign = Office.Create("Yabancı büro", stranger, Now);
        var c = Company.Create(foreign.Id, "C", TestData.NewVkn(), BookType.Balance, Now);

        db.Offices.AddRange(office, foreign);
        db.Companies.AddRange(a, b, c);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, client, stranger, office);
    }

    [Fact]
    public async Task SahipBuronunTumFirmalariniGorur()
    {
        var w = await SeedAsync();
        Assert.Equal(["A", "B"], await VisibleNamesAsync(w.Owner));
    }

    [Fact]
    public async Task CalisanYalnizAtananFirmayiGorur()
    {
        var w = await SeedAsync();
        Assert.Equal(["A"], await VisibleNamesAsync(w.Staff));
    }

    [Fact]
    public async Task MukellefYalnizKendiFirmasiniGorur()
    {
        var w = await SeedAsync();
        Assert.Equal(["B"], await VisibleNamesAsync(w.Client));
    }

    [Fact]
    public async Task BaskaBuroHicbirFirmamiziGormez()
    {
        var w = await SeedAsync();
        Assert.Equal(["C"], await VisibleNamesAsync(w.Stranger));
    }

    [Fact]
    public async Task BurodanCikanCalisanAtamaKalsaBileGoremez()
    {
        var w = await SeedAsync();
        await using (var db = postgres.CreateContext())
        {
            var office = await db.Offices.SingleAsync(o => o.Id == w.Office.Id, Ct);
            office.RemoveMember(w.Staff);
            await db.SaveChangesAsync(Ct);
        }

        Assert.Empty(await VisibleNamesAsync(w.Staff));
    }

    [Fact]
    public async Task KullaniciSilinceUyelikleriDeSilinir()
    {
        var w = await SeedAsync();
        await using (var db = postgres.CreateContext())
        {
            await db.Users.Where(u => u.Id == w.Client).ExecuteDeleteAsync(Ct);
        }

        await using var check = postgres.CreateContext();
        var b = await check.Companies.SingleAsync(c => c.Name == "B" && c.OfficeId == w.Office.Id, Ct);
        Assert.Empty(b.Members);
    }

    [Fact]
    public async Task AyniBurodaAyniVergiNumarasiIkinciKezAcilamaz()
    {
        await using var db = postgres.CreateContext();
        var office = Office.Create("Büro", await TestData.NewUserAsync(db), Now);
        var vkn = TestData.NewVkn();
        db.Offices.Add(office);
        db.Companies.AddRange(
            Company.Create(office.Id, "Bir", vkn, BookType.Balance, Now),
            Company.Create(office.Id, "İki", vkn, BookType.Balance, Now));

        await Assert.ThrowsAsync<DbUpdateException>(() => db.SaveChangesAsync(Ct));
    }
}
