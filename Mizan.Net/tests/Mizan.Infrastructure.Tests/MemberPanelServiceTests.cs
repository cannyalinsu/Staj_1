using Microsoft.Extensions.Time.Testing;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Books;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Mükellef paneli: yalnız üyesi olduğu firmalar; taslak ve ret sayılmaz; KDV devri geçen aydan bu aya geçer.
public class MemberPanelServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private MemberPanelService Service() => new(postgres.CreateContext(), new FakeTimeProvider(Now));   // 7 Aralık 2026

    private static Document Doc(Guid companyId, Guid by, Direction direction, DateOnly date, decimal @base, DocStatus status)
    {
        var vat = @base * 0.2m;
        var d = Document.Create(companyId, by, DocSource.Manual,
            new DocumentData(direction, DocType.EInvoice, "Karşı taraf", "1234567890", null, "A1", null, null, date,
                [new VatLine(20, @base, vat)], @base + vat, Payment.Credit, Category.Other), Now);
        if (status != DocStatus.Draft) d.Submit();
        if (status == DocStatus.Approved) d.Approve(by, Now);
        if (status == DocStatus.Rejected) d.Reject(by, "Ret", Now);
        return d;
    }

    [Fact]
    public async Task UyeOlduguFirmalarinAyOzetiVeTahminiKdv()
    {
        Guid owner, member, stranger, companyId;
        await using (var db = postgres.CreateContext())
        {
            owner = await NewUserAsync(db);
            member = await NewUserAsync(db);
            stranger = await NewUserAsync(db);
            var office = Office.Create("Deniz Müşavirlik", owner, Now);
            var company = Company.Create(office.Id, "Kırtasiye", NewVkn(), BookType.Balance, Now);
            var other = Company.Create(office.Id, "Başka firma", NewVkn(), BookType.Balance, Now);
            company.AddMember(member);
            other.AddMember(stranger);
            db.Offices.Add(office);
            db.Companies.AddRange(company, other);
            db.Documents.AddRange(
                Doc(company.Id, member, Direction.Purchase, new DateOnly(2026, 11, 3), 100, DocStatus.Approved),
                Doc(company.Id, member, Direction.Sale, new DateOnly(2026, 12, 5), 1_000, DocStatus.Sent),
                Doc(company.Id, member, Direction.Purchase, new DateOnly(2026, 12, 6), 50, DocStatus.Sent),
                Doc(company.Id, member, Direction.Sale, new DateOnly(2026, 12, 6), 9_999, DocStatus.Draft),
                Doc(company.Id, member, Direction.Purchase, new DateOnly(2026, 12, 6), 7_777, DocStatus.Rejected),
                Doc(other.Id, stranger, Direction.Sale, new DateOnly(2026, 12, 1), 5_000, DocStatus.Sent));
            await db.SaveChangesAsync(Ct);
            companyId = company.Id;
        }

        var summary = Assert.Single(await Service().SummaryAsync(member, Ct));
        Assert.Equal((companyId, "Kırtasiye", "Deniz Müşavirlik"), (summary.Id, summary.Name, summary.OfficeName));
        Assert.Equal(new MonthTotals(2026, 12, 1_000m, 50m, 2), summary.Current);
        Assert.Equal(new MonthTotals(2026, 11, 0m, 100m, 1), summary.Previous);
        Assert.Equal((0m, 20m), (summary.PreviousVat.Payable, summary.PreviousVat.CarryOut));   // Kasım: 20 devreden
        Assert.Equal((170m, 20m), (summary.CurrentVat.Payable, summary.CurrentVat.CarryIn));     // 200 − 10 − 20
        Assert.NotEmpty(summary.Deadlines);
        Assert.All(summary.Deadlines, d => Assert.True(d.Date >= new DateOnly(2026, 12, 7)));

        // Büro sahibi üye değil: mükellef özeti yok (müşavir kendi sayfalarını kullanır).
        Assert.Empty(await Service().SummaryAsync(owner, Ct));
        Assert.Equal("Başka firma", Assert.Single(await Service().SummaryAsync(stranger, Ct)).Name);
    }

    [Fact]
    public async Task YalnizGelecekTarihliBelgeVarsaOzetBos()
    {
        Guid member;
        await using (var db = postgres.CreateContext())
        {
            var owner = await NewUserAsync(db);
            member = await NewUserAsync(db);
            var office = Office.Create("Büro", owner, Now);
            var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Business, Now);
            company.AddMember(member);
            db.Offices.Add(office);
            db.Companies.Add(company);
            db.Documents.Add(Doc(company.Id, member, Direction.Sale, new DateOnly(2027, 3, 1), 100, DocStatus.Sent));
            await db.SaveChangesAsync(Ct);
        }
        var summary = Assert.Single(await Service().SummaryAsync(member, Ct));
        Assert.Equal((0, 0m, 0m), (summary.Current.Count, summary.CurrentVat.Payable, summary.PreviousVat.CarryOut));
    }
}
