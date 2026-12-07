using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Records;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Firma yan kayıtları (demirbaş, personel, cari): firmayı gören yazar ve okur; başkası 404 alır.
public class RecordServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private RecordService Service() => new(postgres.CreateContext(), new FakeTimeProvider(Now));

    private sealed record World(Guid Owner, Guid Staff, Guid Client, Guid Unassigned, Guid Stranger, Guid Company, Guid OtherCompany);

    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var unassigned = await NewUserAsync(db);
        var client = await NewUserAsync(db);
        var stranger = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        office.AddStaff(unassigned);
        var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Balance, Now);
        var other = Company.Create(office.Id, "Diğer", NewVkn(), BookType.Balance, Now);
        company.AssignStaff(office, staff);
        company.AddMember(client);
        db.Offices.Add(office);
        db.Companies.AddRange(company, other);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, client, unassigned, stranger, company.Id, other.Id);
    }

    private const string Employee = """{"name":"Ali Veli","tckn":"10000000146","gross":30000}""";

    [Fact]
    public async Task MukellefinYazdiginiBuroVeAtananCalisanOkurBaskasi404Alir()
    {
        var w = await SeedAsync();
        var id = Guid.NewGuid();
        await Service().SaveAsync(w.Client, w.Company, RecordKind.Employee, id, Employee, Ct);

        foreach (var reader in new[] { w.Owner, w.Staff, w.Client })
            Assert.Equal(id, Assert.Single(await Service().ListAsync(reader, w.Company, RecordKind.Employee, Ct)).Id);
        Assert.Empty(await Service().ListAsync(w.Owner, w.Company, RecordKind.Move, Ct));   // tür ayrı

        foreach (var outsider in new[] { w.Unassigned, w.Stranger })
        {
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ListAsync(outsider, w.Company, RecordKind.Employee, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().SaveAsync(outsider, w.Company, RecordKind.Employee, id, "{}", Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().DeleteAsync(outsider, w.Company, RecordKind.Employee, id, Ct));
        }
        Assert.Single(await Service().ListAsync(w.Owner, w.Company, RecordKind.Employee, Ct));
    }

    [Fact]
    public async Task KayitDegisirSilinirBaskaFirmayaYaDaTureTasinamaz()
    {
        var w = await SeedAsync();
        var id = Guid.NewGuid();
        await Service().SaveAsync(w.Client, w.Company, RecordKind.Employee, id, Employee, Ct);
        await Service().SaveAsync(w.Staff, w.Company, RecordKind.Employee, id, """{"name":"Ali Veli","gross":35000}""", Ct);
        Assert.Contains("35000", Assert.Single(await Service().ListAsync(w.Owner, w.Company, RecordKind.Employee, Ct)).Data, StringComparison.Ordinal);

        // Sahip iki firmayı da görür; aynı kimlik öteki firmaya ya da başka türe yazılamaz.
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().SaveAsync(w.Owner, w.OtherCompany, RecordKind.Employee, id, "{}", Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().SaveAsync(w.Owner, w.Company, RecordKind.Move, id, "{}", Ct));
        await Service().DeleteAsync(w.Owner, w.OtherCompany, RecordKind.Employee, id, Ct);   // başka firma adıyla silinmez
        Assert.Single(await Service().ListAsync(w.Owner, w.Company, RecordKind.Employee, Ct));

        await Service().DeleteAsync(w.Client, w.Company, RecordKind.Employee, id, Ct);
        await Service().DeleteAsync(w.Client, w.Company, RecordKind.Employee, id, Ct);       // tekrar: sessiz
        Assert.Empty(await Service().ListAsync(w.Owner, w.Company, RecordKind.Employee, Ct));
    }

    [Fact]
    public async Task GecersizIcerikReddedilir()
    {
        var w = await SeedAsync();
        foreach (var bad in new[] { "[1,2]", "\"metin\"", "{bozuk", "{\"a\":\"" + new string('x', CompanyRecord.MaxBytes) + "\"}" })
            await Assert.ThrowsAsync<DomainException>(() => Service().SaveAsync(w.Client, w.Company, RecordKind.Asset, Guid.NewGuid(), bad, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().SaveAsync(w.Client, w.Company, RecordKind.Asset, Guid.Empty, "{}", Ct));
    }

    [Fact]
    public async Task FirmaVeTurBasinaKayitSayisiSinirli()
    {
        var w = await SeedAsync();
        await using (var db = postgres.CreateContext())
        {
            db.CompanyRecords.AddRange(Enumerable.Range(0, CompanyRecord.MaxPerKind)
                .Select(_ => CompanyRecord.Create(Guid.NewGuid(), w.Company, RecordKind.Move, "{}", w.Client, Now)));
            await db.SaveChangesAsync(Ct);
        }

        await Assert.ThrowsAsync<DomainException>(() => Service().SaveAsync(w.Client, w.Company, RecordKind.Move, Guid.NewGuid(), "{}", Ct));
        await Service().SaveAsync(w.Client, w.Company, RecordKind.Employee, Guid.NewGuid(), "{}", Ct);   // başka tür ayrı sayılır
        var first = (await Service().ListAsync(w.Owner, w.Company, RecordKind.Move, Ct))[0];
        await Service().SaveAsync(w.Client, w.Company, RecordKind.Move, first.Id, """{"a":1}""", Ct);   // var olan değişir
    }
}
