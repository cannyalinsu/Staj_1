using Microsoft.Extensions.Time.Testing;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Books;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Defter verisi: yalnız firmanın müşavirine; taslak ve ret hesaba girmez; bozuk yan kayıt sayılır, hesaba katılmaz.
public class BooksServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _clock = new(Now);

    private BooksService Service() => new(postgres.CreateContext(), _clock);

    private sealed record World(Guid Owner, Guid Staff, Guid OtherStaff, Guid Member, Guid Stranger, Guid Company);

    private static Document Doc(Guid companyId, Guid by, DocStatus status)
    {
        var d = Document.Create(companyId, by, DocSource.Manual,
            new DocumentData(Direction.Purchase, DocType.EInvoice, "Satıcı", "1234567890", null, "A1", null, null, new DateOnly(2026, 11, 3),
                [new VatLine(20, 100, 20)], 120, Payment.Credit, Category.Other), Now);
        if (status != DocStatus.Draft) d.Submit();
        if (status == DocStatus.Approved) d.Approve(by, Now);
        if (status == DocStatus.Rejected) d.Reject(by, "Ret", Now);
        return d;
    }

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
        db.Documents.AddRange(Doc(company.Id, member, DocStatus.Approved), Doc(company.Id, member, DocStatus.Sent),
            Doc(company.Id, member, DocStatus.Draft), Doc(company.Id, member, DocStatus.Rejected));
        db.CompanyRecords.AddRange(
            CompanyRecord.Create(Guid.NewGuid(), company.Id, RecordKind.Employee,
                """{"name":"Ali","gross":33030,"start":1767214800000}""", member, Now),
            CompanyRecord.Create(Guid.NewGuid(), company.Id, RecordKind.Move, """{"kind":"payment"}""", member, Now));
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, otherStaff, member, stranger, company.Id);
    }

    [Fact]
    public async Task MusavirTaslakVeRetDisindakiBelgeleriVeKayitlariAlir()
    {
        var w = await SeedAsync();

        foreach (var advisor in new[] { w.Owner, w.Staff })
        {
            BooksData? computed = null;
            var data = await Service().LoadAsync(advisor, w.Company, Ct, d => computed = d);
            Assert.NotNull(data);
            Assert.Same(data, computed);   // hesap kilidin içinde, aynı veriyle çalıştı
            Assert.Equal(new[] { DocStatus.Approved, DocStatus.Sent }.Order(), data.Documents.Select(d => d.Status).Order());
            Assert.Equal("Ali", Assert.Single(data.Employees).Name);
            Assert.Empty(data.Moves);
            Assert.Equal(1, data.Unreadable);   // tarihsiz hareket
        }
    }

    [Fact]
    public async Task AtanmamisCalisanMukellefVeYabanciGoremez()
    {
        var w = await SeedAsync();

        var computed = 0;
        foreach (var user in new[] { w.OtherStaff, w.Member, w.Stranger })
            Assert.Null(await Service().LoadAsync(user, w.Company, Ct, _ => computed++));
        Assert.Null(await Service().LoadAsync(w.Owner, Guid.NewGuid(), Ct, _ => computed++));
        Assert.Equal(0, computed);
    }
}
