using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Offices;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Büro işleri: beyan durum çizelgesi, müşavirlik ücreti, büro içi işler. Kim neyi görür, kim neyi değiştirir.
public class OfficeWorkServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private static readonly DateOnly Nov = new(2026, 11, 1);

    private FilingService Filings() => new(postgres.CreateContext(), new FakeTimeProvider(Now));
    private FeeService Fees() => new(postgres.CreateContext(), new FakeTimeProvider(Now));
    private TaskService Tasks() => new(postgres.CreateContext(), new FakeTimeProvider(Now));

    private sealed record World(Guid Owner, Guid Staff, Guid OtherStaff, Guid Member, Guid Stranger, Guid Office, Guid Company, Guid Freelance, Guid Unassigned);

    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var otherStaff = await NewUserAsync(db);
        var member = await NewUserAsync(db);
        var stranger = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        office.AddStaff(otherStaff);
        var company = Company.Create(office.Id, "A Firma", NewVkn(), BookType.Balance, Now);
        var freelance = Company.Create(office.Id, "B Serbest", NewVkn(), BookType.Freelance, Now);
        var unassigned = Company.Create(office.Id, "C Atanmamış", NewVkn(), BookType.Business, Now);
        company.AssignStaff(office, staff);
        freelance.AssignStaff(office, staff);
        company.AddMember(member);
        var foreignOffice = Office.Create("Yabancı", stranger, Now);
        db.Offices.AddRange(office, foreignOffice);
        db.Companies.AddRange(company, freelance, unassigned);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, otherStaff, member, stranger, office.Id, company.Id, freelance.Id, unassigned.Id);
    }

    [Fact]
    public async Task BeyanCizelgesiMusavireGoreSerbestMesleginBaBsYok()
    {
        var w = await SeedAsync();
        await Filings().SetAsync(w.Staff, w.Company, FilingKind.Vat, Nov, FilingState.Filed, new DateOnly(2026, 12, 20), "tahakkuk alındı", Ct);
        await Filings().SetAsync(w.Owner, w.Company, FilingKind.BaBs, Nov, FilingState.NotRequired, null, null, Ct);

        var ownerBoard = await Filings().BoardAsync(w.Owner, Nov, Ct);
        Assert.Equal(["A Firma", "B Serbest", "C Atanmamış"], ownerBoard.Rows.Select(r => r.CompanyName));
        var a = ownerBoard.Rows[0].Cells.ToDictionary(c => c.Kind);
        Assert.Equal((FilingState.Filed, new DateOnly(2026, 12, 20)), (a[FilingKind.Vat].State!.Value, a[FilingKind.Vat].FiledOn!.Value));
        Assert.Equal(FilingState.NotRequired, a[FilingKind.BaBs].State);
        Assert.Null(a[FilingKind.Withholding].State);
        Assert.Equal(new DateOnly(2026, 12, 28), a[FilingKind.Vat].Due);
        Assert.False(ownerBoard.Rows[1].Cells.Single(c => c.Kind == FilingKind.BaBs).Applies);

        // Çalışan yalnız atandığı firmaları görür; mükellef ve yabancı hiçbirini.
        Assert.Equal(["A Firma", "B Serbest"], (await Filings().BoardAsync(w.Staff, Nov, Ct)).Rows.Select(r => r.CompanyName));
        Assert.Empty((await Filings().BoardAsync(w.Member, Nov, Ct)).Rows);
        Assert.Empty((await Filings().BoardAsync(w.Stranger, Nov, Ct)).Rows);
        await Assert.ThrowsAsync<CompanyNotFoundException>(() =>
            Filings().SetAsync(w.Staff, w.Unassigned, FilingKind.Vat, Nov, FilingState.Filed, Nov, null, Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() =>
            Filings().SetAsync(w.Member, w.Company, FilingKind.Vat, Nov, FilingState.Filed, Nov, null, Ct));
        await Assert.ThrowsAsync<DomainException>(() =>
            Filings().SetAsync(w.Owner, w.Freelance, FilingKind.BaBs, Nov, FilingState.Filed, Nov, null, Ct));
        await Assert.ThrowsAsync<DomainException>(() => // geçici vergi Kasım'da yok
            Filings().SetAsync(w.Owner, w.Company, FilingKind.Provisional, Nov, FilingState.Filed, Nov, null, Ct));

        // İşaret kaldırılınca bekliyor.
        await Filings().SetAsync(w.Owner, w.Company, FilingKind.Vat, Nov, null, null, null, Ct);
        Assert.Null((await Filings().BoardAsync(w.Owner, Nov, Ct)).Rows[0].Cells.Single(c => c.Kind == FilingKind.Vat).State);
    }

    [Fact]
    public async Task UcretYalnizSahipteTahakkukAyBasinaBirKez()
    {
        var w = await SeedAsync();
        await Fees().SetPlanAsync(w.Owner, w.Company, 5000m, Nov, Ct);
        await Fees().SetPlanAsync(w.Owner, w.Freelance, 2500.505m, new DateOnly(2026, 12, 1), Ct);

        Assert.Equal(1, await Fees().AccrueAsync(w.Owner, Nov, Ct));          // serbest Aralık'ta başlıyor
        Assert.Equal(0, await Fees().AccrueAsync(w.Owner, Nov, Ct));          // ikinci kez eklenmez
        Assert.Equal(2, await Fees().AccrueAsync(w.Owner, new DateOnly(2026, 12, 15), Ct));
        await Fees().AddAsync(w.Owner, w.Company, FeeKind.Payment, new DateOnly(2026, 12, 5), 4000m, "Havale", Ct);

        var rows = await Fees().OverviewAsync(w.Owner, Ct);
        var a = rows.Single(r => r.CompanyId == w.Company);
        Assert.Equal((10000m, 4000m, 6000m, new DateOnly(2026, 12, 5)), (a.Charged, a.Paid, a.Balance, a.LastPayment!.Value));
        Assert.Equal(2500.51m, rows.Single(r => r.CompanyId == w.Freelance).MonthlyFee);
        Assert.Null(rows.Single(r => r.CompanyId == w.Unassigned).MonthlyFee);

        var account = (await Fees().AccountAsync(w.Owner, w.Company, Ct))!;
        Assert.Equal(6000m, account.Balance);
        Assert.Equal("Aralık 2026 ücreti", account.Entries.Single(e => e.Period == new DateOnly(2026, 12, 1)).Note);

        // Çalışan, mükellef, yabancı göremez ve yazamaz.
        Assert.Empty(await Fees().OverviewAsync(w.Staff, Ct));
        Assert.Null(await Fees().AccountAsync(w.Staff, w.Company, Ct));
        Assert.Null(await Fees().AccountAsync(w.Member, w.Company, Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Fees().AddAsync(w.Staff, w.Company, FeeKind.Payment, Nov, 1m, null, Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Fees().SetPlanAsync(w.Stranger, w.Company, 1m, Nov, Ct));
        Assert.Equal(0, await Fees().AccrueAsync(w.Stranger, Nov, Ct));

        // Ücret hareketi olan firma silinmez; hareket başka firmanın kimliğiyle silinmez.
        await using (var db = postgres.CreateContext())
        {
            var version = await db.Companies.Where(c => c.Id == w.Freelance).Select(c => EF.Property<uint>(c, "Version")).SingleAsync(Ct);
            var ex = await Assert.ThrowsAsync<DomainException>(() =>
                new CompanyService(db, new FakeTimeProvider(Now)).DeleteAsync(w.Owner, w.Freelance, version, Ct));
            Assert.Contains("Ücret hareketi", ex.Message, StringComparison.Ordinal);
        }
        var entry = account.Entries[0];
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Fees().DeleteAsync(w.Owner, w.Freelance, entry.Id, Ct));
        await Fees().DeleteAsync(w.Owner, w.Company, entry.Id, Ct);
        Assert.Equal(account.Entries.Count - 1, (await Fees().AccountAsync(w.Owner, w.Company, Ct))!.Entries.Count);
    }

    [Fact]
    public async Task IsleriSahipHepsiniCalisanKendisininkiniGorur()
    {
        var w = await SeedAsync();
        var forStaff = await Tasks().CreateAsync(w.Owner, w.Office, new TaskInput("KDV beyannamesi", null, new DateOnly(2026, 12, 28), w.Company, w.Staff), Ct);
        var forOther = await Tasks().CreateAsync(w.Owner, w.Office, new TaskInput("Bordro", null, null, w.Unassigned, w.OtherStaff), Ct);
        var own = await Tasks().CreateAsync(w.Staff, w.Office, new TaskInput("Mutabakat", "cari", null, w.Freelance, w.Staff), Ct);

        Assert.Equal(3, (await Tasks().ListAsync(w.Owner, TaskFilter.Open, Ct)).Count);
        var staffList = await Tasks().ListAsync(w.Staff, TaskFilter.Open, Ct);
        Assert.Equal([forStaff, own], staffList.Select(t => t.Id));               // son günü olan önce
        Assert.Equal("A Firma", staffList[0].CompanyName);
        Assert.False(staffList[0].CanEdit);                                     // sahibin açtığı
        Assert.True(staffList[1].CanEdit);                                      // kendi açıp kendine atadığı
        Assert.Empty(await Tasks().ListAsync(w.Member, TaskFilter.Open, Ct));
        Assert.Empty(await Tasks().ListAsync(w.Stranger, TaskFilter.Open, Ct));
        Assert.Null(await Tasks().GetAsync(w.Staff, forOther, Ct));

        // Çalışan başkasına iş açamaz, atanmadığı firmaya iş açamaz, sahibin işini değiştiremez.
        await Assert.ThrowsAsync<DomainException>(() =>
            Tasks().CreateAsync(w.Staff, w.Office, new TaskInput("x", null, null, null, w.OtherStaff), Ct));
        await Assert.ThrowsAsync<DomainException>(() => // sorumsuz iş açıp göremez hâle getiremez
            Tasks().CreateAsync(w.Staff, w.Office, new TaskInput("x", null, null, null, null), Ct));
        await Assert.ThrowsAsync<DomainException>(() =>
            Tasks().CreateAsync(w.Staff, w.Office, new TaskInput("x", null, null, w.Unassigned, w.Staff), Ct));
        await Assert.ThrowsAsync<DomainException>(() =>
            Tasks().UpdateAsync(w.Staff, forStaff, new TaskInput("y", null, null, null, w.Staff), staffList[0].Version, Ct));
        await Assert.ThrowsAsync<TaskNotFoundException>(() => Tasks().SetDoneAsync(w.Staff, forOther, true, 0, Ct));
        await Assert.ThrowsAsync<TaskNotFoundException>(() =>
            Tasks().CreateAsync(w.Stranger, w.Office, new TaskInput("x", null, null, null, null), Ct));
        await Assert.ThrowsAsync<DomainException>(() => // yabancı büronun üyesi sorumlu olamaz
            Tasks().CreateAsync(w.Owner, w.Office, new TaskInput("x", null, null, null, w.Stranger), Ct));

        // Sorumlu tamamlar; eski sürümle ikinci değişiklik reddedilir.
        await Tasks().SetDoneAsync(w.Staff, forStaff, true, staffList[0].Version, Ct);
        await Assert.ThrowsAsync<DomainException>(() => Tasks().SetDoneAsync(w.Owner, forStaff, false, staffList[0].Version, Ct));
        Assert.Equal([forStaff], (await Tasks().ListAsync(w.Owner, TaskFilter.Done, Ct)).Select(t => t.Id));
        Assert.Equal((1, 0), await Tasks().MineAsync(w.Staff, new DateOnly(2026, 12, 29), Ct));

        await Tasks().DeleteAsync(w.Staff, own, staffList[1].Version, Ct);
        Assert.Empty(await Tasks().ListAsync(w.Staff, TaskFilter.Open, Ct));
    }
}
