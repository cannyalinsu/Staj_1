using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Books;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Elle fiş ve dönem kilidi: yalnız firmanın müşavirleri; kilitli döneme fiş girilmez, fiş değişmez, belge onaylanmaz.
public class JournalServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _clock = new(Now);

    private JournalService Service() => new(postgres.CreateContext(), _clock);

    private DocumentService Documents() =>
        new(postgres.CreateContext(), _clock, new MemoryImages(), new DocumentReader(NullLogger<DocumentReader>.Instance, TestOcr.Recognizer));

    private sealed record World(Guid Owner, Guid Staff, Guid OtherStaff, Guid Member, Guid Stranger, Guid Company);

    private static ManualInput Input(DateOnly date, decimal amount = 150m, string description = "Banka masrafı") =>
        new(date, description, [new ManualLine("770", amount, 0, ""), new ManualLine("102.01", 0, amount, "Ziraat")]);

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
        var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Balance, Now);
        company.AssignStaff(office, staff);
        company.AddMember(member);
        db.Offices.Add(office);
        db.Companies.Add(company);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, otherStaff, member, stranger, company.Id);
    }

    [Fact]
    public async Task MusavirFisEklerDuzenlerSiler()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Staff, w.Company, Input(new DateOnly(2026, 11, 30)), Ct);

        var row = Assert.Single((await Service().ListAsync(w.Owner, w.Company, 2026, Ct))!);
        Assert.Equal((id, 150m, 2, false), (row.Id, row.Total, row.LineCount, row.Locked));
        Assert.Empty((await Service().ListAsync(w.Owner, w.Company, 2025, Ct))!);

        var view = (await Service().GetAsync(w.Owner, id, Ct))!;
        Assert.Equal(("Firma", "102.01", "Ziraat"), (view.CompanyName, view.Entry.Lines[1].Account, view.Entry.Lines[1].Note));
        var v2 = await Service().UpdateAsync(w.Owner, id, Input(new DateOnly(2026, 11, 29), 200m, "Düzeltildi"), view.Version, Ct);

        // Eski sürümle değişiklik ve silme reddedilir: başkasının düzeltmesinin üstüne yazılmaz.
        await Assert.ThrowsAsync<DomainException>(() => Service().UpdateAsync(w.Staff, id, Input(new DateOnly(2026, 11, 29)), view.Version, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().DeleteAsync(w.Staff, id, view.Version, Ct));
        Assert.Equal(("Düzeltildi", 200m), ((await Service().GetAsync(w.Staff, id, Ct))!.Entry.Description, (await Service().GetAsync(w.Staff, id, Ct))!.Entry.Total));

        await Service().DeleteAsync(w.Staff, id, v2, Ct);
        Assert.Null(await Service().GetAsync(w.Owner, id, Ct));
    }

    [Fact]
    public async Task DengesizFisKaydedilmez()
    {
        var w = await SeedAsync();
        var unbalanced = new ManualInput(new DateOnly(2026, 11, 30), "Hatalı", [new ManualLine("770", 100, 0, ""), new ManualLine("102", 0, 90, "")]);
        var ex = await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Owner, w.Company, unbalanced, Ct));
        Assert.Contains("eşit değil", ex.Message, StringComparison.Ordinal);
        Assert.Empty((await Service().ListAsync(w.Owner, w.Company, 2026, Ct))!);
    }

    [Fact]
    public async Task MukellefYabanciVeAtanmamisCalisanFisGormezYazamaz()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Owner, w.Company, Input(new DateOnly(2026, 11, 30)), Ct);
        var version = (await Service().GetAsync(w.Owner, id, Ct))!.Version;

        foreach (var outsider in new[] { w.Member, w.Stranger, w.OtherStaff })
        {
            Assert.Null(await Service().ListAsync(outsider, w.Company, 2026, Ct));
            Assert.Null(await Service().GetAsync(outsider, id, Ct));
            Assert.Null(await Service().LockAsync(outsider, w.Company, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().CreateAsync(outsider, w.Company, Input(new DateOnly(2026, 11, 30)), Ct));
            await Assert.ThrowsAsync<ManualEntryNotFoundException>(() => Service().UpdateAsync(outsider, id, Input(new DateOnly(2026, 11, 30), 1m), version, Ct));
            await Assert.ThrowsAsync<ManualEntryNotFoundException>(() => Service().DeleteAsync(outsider, id, version, Ct));
        }
        Assert.Equal(150m, (await Service().GetAsync(w.Owner, id, Ct))!.Entry.Total);
    }

    [Fact]
    public async Task KilitliDonemeFisGirilmezFisDegismezSilinmez()
    {
        var w = await SeedAsync();
        var october = await Service().CreateAsync(w.Owner, w.Company, Input(new DateOnly(2026, 10, 31)), Ct);
        var november = await Service().CreateAsync(w.Owner, w.Company, Input(new DateOnly(2026, 11, 1)), Ct);
        await Service().SetLockAsync(w.Owner, w.Company, new DateOnly(2026, 10, 31), Ct);

        Assert.Equal(new DateOnly(2026, 10, 31), (await Service().LockAsync(w.Staff, w.Company, Ct))!.LockedThrough);
        Assert.Equal([true, false], (await Service().ListAsync(w.Owner, w.Company, 2026, Ct))!.Select(r => r.Locked));
        var oct = (await Service().GetAsync(w.Owner, october, Ct))!;
        var nov = (await Service().GetAsync(w.Owner, november, Ct))!;
        Assert.True(oct.Locked);

        await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Staff, w.Company, Input(new DateOnly(2026, 10, 15)), Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().UpdateAsync(w.Owner, october, Input(new DateOnly(2026, 11, 5)), oct.Version, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().DeleteAsync(w.Owner, october, oct.Version, Ct));
        // Açık dönemdeki fiş kilitli tarihe taşınamaz.
        await Assert.ThrowsAsync<DomainException>(() => Service().UpdateAsync(w.Owner, november, Input(new DateOnly(2026, 10, 31)), nov.Version, Ct));
        // Açık dönem serbest.
        await Service().CreateAsync(w.Staff, w.Company, Input(new DateOnly(2026, 11, 1)), Ct);

        // Kilit kalkınca kilitli fiş yine değişir.
        await Service().SetLockAsync(w.Owner, w.Company, null, Ct);
        await Service().DeleteAsync(w.Owner, october, oct.Version, Ct);
        Assert.Null(await Service().GetAsync(w.Owner, october, Ct));
    }

    [Fact]
    public async Task KilidiYalnizBuroSahibiDegistirirAySonuOlmali()
    {
        var w = await SeedAsync();
        Assert.True((await Service().LockAsync(w.Owner, w.Company, Ct))!.CanChange);
        Assert.False((await Service().LockAsync(w.Staff, w.Company, Ct))!.CanChange);

        await Assert.ThrowsAsync<DomainException>(() => Service().SetLockAsync(w.Staff, w.Company, new DateOnly(2026, 10, 31), Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().SetLockAsync(w.Member, w.Company, new DateOnly(2026, 10, 31), Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().SetLockAsync(w.Stranger, w.Company, new DateOnly(2026, 10, 31), Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().SetLockAsync(w.Owner, w.Company, new DateOnly(2026, 10, 30), Ct));
        Assert.Null((await Service().LockAsync(w.Owner, w.Company, Ct))!.LockedThrough);
    }

    [Fact]
    public async Task KilitliDonemdekiBelgeOnaylanmazTopluOnaydaAtlanir()
    {
        var w = await SeedAsync();
        Guid october, november;
        await using (var db = postgres.CreateContext())
        {
            Document Sent(DateOnly date)
            {
                var d = Document.Create(w.Company, w.Member, DocSource.Manual,
                    new DocumentData(Direction.Purchase, DocType.EInvoice, "Satıcı", "1234567890", null, "A1", null, null, date,
                        [new VatLine(20, 100, 20)], 120, Payment.Credit, Category.Other), Now);
                d.Submit();
                return d;
            }
            var a = Sent(new DateOnly(2026, 10, 20));
            var b = Sent(new DateOnly(2026, 11, 20));
            db.Documents.AddRange(a, b);
            await db.SaveChangesAsync(Ct);
            (october, november) = (a.Id, b.Id);
        }
        await Service().SetLockAsync(w.Owner, w.Company, new DateOnly(2026, 10, 31), Ct);

        var view = (await Documents().GetAsync(w.Owner, october, Ct))!;
        var ex = await Assert.ThrowsAsync<DomainException>(() => Documents().ApproveOneAsync(w.Owner, october, view.Version, Ct));
        Assert.Contains("kilitli", ex.Message, StringComparison.Ordinal);

        var nov = (await Documents().GetAsync(w.Owner, november, Ct))!;
        var result = await Documents().ApproveAsync(w.Staff, w.Company, [(october, view.Version), (november, nov.Version)], Ct);
        Assert.Equal((1, 1), (result.Approved, result.Skipped));
        await using var check = postgres.CreateContext();
        Assert.Equal(DocStatus.Sent, (await check.Documents.SingleAsync(d => d.Id == october, Ct)).Status);
        Assert.Equal(DocStatus.Approved, (await check.Documents.SingleAsync(d => d.Id == november, Ct)).Status);
    }

    [Fact]
    public async Task DefterElleFisleriAlirFisliFirmaSilinmez()
    {
        var w = await SeedAsync();
        await using (var db = postgres.CreateContext())
        {
            var company = await db.Companies.SingleAsync(c => c.Id == w.Company, Ct);
            company.RemoveMember(w.Member);   // mükellefsiz: silmeyi yalnız fiş durdursun
            await db.SaveChangesAsync(Ct);
        }
        await Service().CreateAsync(w.Owner, w.Company, Input(new DateOnly(2026, 11, 30)), Ct);

        var data = await new BooksService(postgres.CreateContext(), _clock).LoadAsync(w.Owner, w.Company, Ct);
        var entry = Assert.Single(data!.ManualEntries);
        var journal = Ledger.Journal(data.Documents, data.Assets, data.Company, new PostingConfig(), new DateOnly(2026, 1, 1),
            new DateOnly(2026, 12, 31), data.Employees, data.Moves, data.ManualEntries);
        Assert.Equal([entry.Id, entry.Id], journal.Select(l => l.ManualId));

        var companies = new CompanyService(postgres.CreateContext(), _clock);
        var version = (await companies.GetAsync(w.Owner, w.Company, Ct))!.Version;
        var ex = await Assert.ThrowsAsync<DomainException>(() => companies.DeleteAsync(w.Owner, w.Company, version, Ct));
        Assert.Contains("elle fiş", ex.Message, StringComparison.Ordinal);
    }
}
