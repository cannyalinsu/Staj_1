using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Eksik belge istekleri: müşavir açar/kapatır, mükellef belgeyle ya da notla yanıtlar; başka firma görmez.
public class RequestServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private RequestService Service() => new(postgres.CreateContext(), new FakeTimeProvider(Now));

    private DocumentService Documents() =>
        new(postgres.CreateContext(), new FakeTimeProvider(Now), new MemoryImages(), new DocumentReader(NullLogger<DocumentReader>.Instance, TestOcr.Recognizer));

    private sealed record World(Guid Owner, Guid Staff, Guid OtherStaff, Guid Member, Guid Stranger, Guid Company, Guid OwnDoc, Guid ForeignDoc);

    private static Document Doc(Guid companyId, Guid by) =>
        Document.Create(companyId, by, DocSource.Manual,
            new DocumentData(Direction.Purchase, DocType.EInvoice, "Shell", "1234567890", null, "A1", null, null, new DateOnly(2026, 11, 3),
                [new VatLine(20, 100, 20)], 120, Payment.Credit, Category.Fuel), Now);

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
        var other = Company.Create(office.Id, "Diğer", NewVkn(), BookType.Balance, Now);
        company.AssignStaff(office, staff);
        company.AddMember(member);
        other.AddMember(stranger);
        var own = Doc(company.Id, member);
        var foreign = Doc(other.Id, stranger);
        db.Offices.Add(office);
        db.Companies.AddRange(company, other);
        db.Documents.AddRange(own, foreign);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, otherStaff, member, stranger, company.Id, own.Id, foreign.Id);
    }

    private async Task<uint> VersionAsync(Guid userId, Guid id) => (await Service().GetAsync(userId, id, Ct))!.Version;

    [Fact]
    public async Task MusavirIsterMukellefYanitlarMusavirKapatir()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Staff, w.Company, " Kasım akaryakıt faturası ", "Shell, 3 Kasım", new DateOnly(2026, 12, 15), Ct);

        var seen = Assert.Single(await Service().ListAsync(w.Member, null, null, Ct));
        Assert.Equal(("Kasım akaryakıt faturası", RequestStatus.Open, true, false), (seen.Request.Title, seen.Request.Status, seen.CanAnswer, seen.CanReview));
        Assert.Equal(new RequestCounts(1, 0), await Service().CountsAsync(w.Member, Ct));
        Assert.Equal(new RequestCounts(0, 0), await Service().CountsAsync(w.Owner, Ct));

        // Başka firmanın belgesi bağlanamaz; boş yanıt olmaz.
        await Assert.ThrowsAsync<DomainException>(() => Service().AnswerAsync(w.Member, id, w.ForeignDoc, null, seen.Version, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().AnswerAsync(w.Member, id, null, "  ", seen.Version, Ct));
        await Service().AnswerAsync(w.Member, id, w.OwnDoc, "Yükledim", seen.Version, Ct);

        var answered = (await Service().GetAsync(w.Owner, id, Ct))!;
        Assert.Equal((RequestStatus.Answered, w.OwnDoc, "Shell", "Yükledim"),
            (answered.Request.Status, answered.Request.DocumentId, answered.DocumentTitle, answered.Request.Reply));
        Assert.Equal(new RequestCounts(0, 1), await Service().CountsAsync(w.Owner, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().AnswerAsync(w.Member, id, null, "tekrar", answered.Version, Ct));

        // Mükellef kapatamaz; eski sürümle işlem reddedilir; müşavir yeniden açar, mükellef notla yanıtlar, müşavir kapatır.
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Member, id, answered.Version, Ct));
        await Service().ReopenAsync(w.Owner, id, answered.Version, Ct);
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Owner, id, answered.Version, Ct));
        Assert.Null((await Service().GetAsync(w.Member, id, Ct))!.Request.DocumentId);
        await Service().AnswerAsync(w.Member, id, null, "Bu fatura bizde yok", await VersionAsync(w.Member, id), Ct);
        await Service().CloseAsync(w.Staff, id, await VersionAsync(w.Staff, id), Ct);
        var closed = (await Service().GetAsync(w.Member, id, Ct))!;
        Assert.Equal((RequestStatus.Closed, false, false), (closed.Request.Status, closed.Request.Cancelled, closed.CanAnswer));
    }

    [Fact]
    public async Task AcikIstekKapatilincaIptalSayilir()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Owner, w.Company, "Banka ekstresi", null, null, Ct);
        await Service().CloseAsync(w.Owner, id, await VersionAsync(w.Owner, id), Ct);
        Assert.True((await Service().GetAsync(w.Owner, id, Ct))!.Request.Cancelled);
        Assert.Equal(new RequestCounts(0, 0), await Service().CountsAsync(w.Member, Ct));
        Assert.Single(await Service().ListAsync(w.Member, RequestStatus.Closed, w.Company, Ct));
        Assert.Empty(await Service().ListAsync(w.Member, RequestStatus.Open, null, Ct));
    }

    [Fact]
    public async Task MukellefIsteyemezBaskasiGoremez()
    {
        var w = await SeedAsync();
        await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Member, w.Company, "x", null, null, Ct));
        var id = await Service().CreateAsync(w.Owner, w.Company, "Kira kontratı", null, null, Ct);
        var version = await VersionAsync(w.Owner, id);

        foreach (var outsider in new[] { w.Stranger, w.OtherStaff })
        {
            Assert.Empty(await Service().ListAsync(outsider, null, null, Ct));
            Assert.Null(await Service().GetAsync(outsider, id, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().CreateAsync(outsider, w.Company, "x", null, null, Ct));
            await Assert.ThrowsAsync<RequestNotFoundException>(() => Service().AnswerAsync(outsider, id, null, "not", version, Ct));
            await Assert.ThrowsAsync<RequestNotFoundException>(() => Service().CloseAsync(outsider, id, version, Ct));
        }
        Assert.Equal(RequestStatus.Open, (await Service().GetAsync(w.Owner, id, Ct))!.Request.Status);
    }

    [Fact]
    public async Task YanittakiTaslakSilininceIstekYenidenAcilirNotluYanitKalir()
    {
        var w = await SeedAsync();
        var onlyDoc = await Service().CreateAsync(w.Owner, w.Company, "Kira faturası", null, null, Ct);
        var withNote = await Service().CreateAsync(w.Owner, w.Company, "Elektrik faturası", null, null, Ct);
        await Service().AnswerAsync(w.Member, onlyDoc, w.OwnDoc, null, await VersionAsync(w.Member, onlyDoc), Ct);
        await Service().AnswerAsync(w.Member, withNote, w.OwnDoc, "Ekte", await VersionAsync(w.Member, withNote), Ct);
        Assert.True((await Service().GetAsync(w.Owner, onlyDoc, Ct))!.DocumentDraft);

        await Documents().DeleteAsync(w.Member, w.OwnDoc, (await Documents().GetAsync(w.Member, w.OwnDoc, Ct))!.Version, Ct);

        // Yalnız belgeyle yanıtlanan yeniden açılır (müşavir boş yanıt görmez); notlu yanıt not ile kalır.
        var reopened = (await Service().GetAsync(w.Member, onlyDoc, Ct))!.Request;
        Assert.Equal((RequestStatus.Open, (Guid?)null, (DateTimeOffset?)null), (reopened.Status, reopened.DocumentId, reopened.AnsweredAt));
        var kept = (await Service().GetAsync(w.Member, withNote, Ct))!.Request;
        Assert.Equal((RequestStatus.Answered, (Guid?)null, "Ekte"), (kept.Status, kept.DocumentId, kept.Reply));
        Assert.Equal(new RequestCounts(1, 0), await Service().CountsAsync(w.Member, Ct));
        Assert.Equal(new RequestCounts(0, 1), await Service().CountsAsync(w.Owner, Ct));
    }

    [Fact]
    public async Task KapanmamisIstekSiniriKapalilariSaymaz()
    {
        var w = await SeedAsync();
        await using (var db = postgres.CreateContext())
        {
            for (var i = 0; i < RequestService.MaxOpenPerCompany; i++)
            {
                var r = DocumentRequest.Create(w.Company, $"İstek {i}", null, null, w.Owner, Now);
                if (i == 0) r.Close(Now);
                db.DocumentRequests.Add(r);
            }
            await db.SaveChangesAsync(Ct);
        }
        // 199 kapanmamış + 1 kapalı: bir tane daha açılır, sonraki reddedilir.
        await Service().CreateAsync(w.Owner, w.Company, "Son", null, null, Ct);
        await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Owner, w.Company, "Fazla", null, null, Ct));
    }
}
