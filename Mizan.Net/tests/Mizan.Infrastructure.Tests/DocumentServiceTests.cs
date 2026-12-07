using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Onay kuyruğu: kim görür, kim karar verir; gerçek PostgreSQL (jsonb satırlar, xmin sürümü).
public class DocumentServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private readonly MemoryImages _images = new();

    private DocumentService Service() => new(postgres.CreateContext(), new FakeTimeProvider(Now), _images, new DocumentReader(NullLogger<DocumentReader>.Instance, TestOcr.Recognizer));

    private sealed record World(Guid Owner, Guid Staff, Guid Client, Guid Stranger, Guid Company, Guid OtherCompany);

    /// <summary>Büro: sahip, "Firma"ya atanmış çalışan, "Firma"nın mükellefi; aynı büroda atanmamış "Diğer"; büro dışı biri.</summary>
    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var client = await NewUserAsync(db);
        var stranger = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Balance, Now);
        var other = Company.Create(office.Id, "Diğer", NewVkn(), BookType.Balance, Now);
        company.AssignStaff(office, staff);
        company.AddMember(client);
        db.Offices.Add(office);
        db.Companies.AddRange(company, other);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, client, stranger, company.Id, other.Id);
    }

    private static DocumentData Data(decimal total = 1200m, string? number = null, Category category = Category.Food) =>
        new(Direction.Purchase, DocType.Receipt, "Lokanta", "1234567890", null, number ?? Guid.NewGuid().ToString("N")[..8], null, null,
            new DateOnly(2026, 12, 3), [new VatLine(10, Money.R2(total / 1.1m), Money.R2(total - total / 1.1m))], total, Payment.Card, category);

    private Task<Guid> SendAsync(World w, Guid companyId, DocumentData? data = null) =>
        Service().CreateAsync(w.Client == Guid.Empty ? w.Owner : w.Owner, companyId, DocSource.Ocr, data ?? Data(), submit: true, Ct);

    [Fact]
    public async Task MukellefinGonderdigiBelgeKuyrugaDuserSatirlarSaklanir()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Qr,
            Data() with { Lines = [new VatLine(1, 100m, 1m), new VatLine(20, 1000m, 200m)], Total = 1301m }, submit: true, Ct);

        var inbox = await Service().QueueAsync(w.Staff, w.Company, Ct);
        var row = Assert.Single(inbox!.Waiting);
        Assert.Equal(id, row.Id);
        Assert.Equal("İki KDV oranı ayrıldı", row.Headline.Text);
        Assert.True(row.Ready);

        var view = await Service().GetAsync(w.Owner, id, Ct);
        Assert.Equal([new VatLine(1, 100m, 1m), new VatLine(20, 1000m, 200m)], view!.Document.Lines);
        Assert.Equal(view.Entries.Sum(e => e.Debit), view.Entries.Sum(e => e.Credit));
        Assert.True(view.CanReview);
    }

    [Fact]
    public async Task KuyruguYalnizFirmanınMusaviriGorur()
    {
        var w = await SeedAsync();
        await SendAsync(w, w.Company);

        Assert.NotNull(await Service().QueueAsync(w.Owner, w.Company, Ct));
        Assert.NotNull(await Service().QueueAsync(w.Staff, w.Company, Ct));
        Assert.Null(await Service().QueueAsync(w.Client, w.Company, Ct));        // mükellef karar vermez
        Assert.Null(await Service().QueueAsync(w.Stranger, w.Company, Ct));
        Assert.Null(await Service().QueueAsync(w.Staff, w.OtherCompany, Ct));    // atanmamış

        Assert.Contains(await Service().SummaryAsync(w.Staff, Ct), s => s.CompanyId == w.Company && s.Waiting == 1);
        Assert.Empty(await Service().SummaryAsync(w.Client, Ct));
        Assert.Empty(await Service().SummaryAsync(w.Stranger, Ct));
    }

    [Fact]
    public async Task GorulemeyenBelgeYokSayilir()
    {
        var w = await SeedAsync();
        var id = await SendAsync(w, w.Company);

        Assert.Null(await Service().GetAsync(w.Stranger, id, Ct));
        Assert.Null(await Service().GetAsync(w.Owner, Guid.CreateVersion7(), Ct));
        var client = await Service().GetAsync(w.Client, id, Ct);   // mükellef kendi belgesini görür ama karar veremez
        Assert.False(client!.CanReview);

        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().AskAsync(w.Stranger, id, "?", client.Version, Ct));
        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().ApproveOneAsync(w.Client, id, client.Version, Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() =>
            Service().CreateAsync(w.Stranger, w.Company, DocSource.Manual, Data(), submit: true, Ct));
    }

    [Fact]
    public async Task TopluOnayBaskaFirmaninBelgesineDokunmaz()
    {
        var w = await SeedAsync();
        var mine = await SendAsync(w, w.Company);
        var draft = await Service().CreateAsync(w.Owner, w.Company, DocSource.Manual, Data(), submit: false, Ct);
        var foreign = await SendAsync(w, w.OtherCompany);

        var picks = new List<(Guid, uint)> { (mine, await VersionAsync(w, mine)), (draft, 0), (foreign, 0), (Guid.CreateVersion7(), 0) };
        var result = await Service().ApproveAsync(w.Staff, w.Company, picks, Ct);

        Assert.Equal(1, result.Approved);
        await using var db = postgres.CreateContext();
        var statuses = await db.Documents.Where(d => d.Id == mine || d.Id == draft || d.Id == foreign)
            .ToDictionaryAsync(d => d.Id, d => d.Status, Ct);
        Assert.Equal(DocStatus.Approved, statuses[mine]);
        Assert.Equal(DocStatus.Draft, statuses[draft]);
        Assert.Equal(DocStatus.Sent, statuses[foreign]);

        // Atanmamış firmada toplu onay: firma yokmuş gibi.
        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().ApproveAsync(w.Staff, w.OtherCompany, [(foreign, 0u)], Ct));
    }

    private async Task<uint> VersionAsync(World w, Guid id) => (await Service().GetAsync(w.Owner, id, Ct))!.Version;

    [Fact]
    public async Task TopluOnayAradakiSoruyuEzmez()
    {
        var w = await SeedAsync();
        var id = await SendAsync(w, w.Company);
        var inbox = await Service().QueueAsync(w.Owner, w.Company, Ct);   // A kuyruğu açtı
        var row = Assert.Single(inbox!.Waiting);

        await Service().AskAsync(w.Staff, id, "Hangi araca ait?", row.Version, Ct);   // B soru sordu
        var result = await Service().ApproveAsync(w.Owner, w.Company, [(id, row.Version)], Ct);

        Assert.Equal(0, result.Approved);
        Assert.Equal(1, result.Skipped);
        var now = await Service().GetAsync(w.Owner, id, Ct);
        Assert.Equal(DocStatus.Question, now!.Document.Status);
        Assert.Equal("Hangi araca ait?", now.Document.Note);
    }

    [Fact]
    public async Task TopluOnayYalnizGonderilmisBelgeyi()
    {
        var w = await SeedAsync();
        var id = await SendAsync(w, w.Company);
        var v = await VersionAsync(w, id);
        await Service().AskAsync(w.Owner, id, "Fatura var mı?", v, Ct);
        var asked = await VersionAsync(w, id);

        var result = await Service().ApproveAsync(w.Owner, w.Company, [(id, asked)], Ct);   // güncel sürümle bile

        Assert.Equal(0, result.Approved);
        Assert.Equal(DocStatus.Question, (await Service().GetAsync(w.Owner, id, Ct))!.Document.Status);
    }

    [Fact]
    public async Task SoruSorulanBelgeAyriListedeNotuyla()
    {
        var w = await SeedAsync();
        var id = await SendAsync(w, w.Company);
        var view = await Service().GetAsync(w.Owner, id, Ct);

        await Assert.ThrowsAsync<DomainException>(() => Service().AskAsync(w.Owner, id, "   ", view!.Version, Ct));
        await Service().AskAsync(w.Owner, id, "Bu yemek kimle yendi?", view!.Version, Ct);

        var inbox = await Service().QueueAsync(w.Owner, w.Company, Ct);
        Assert.Empty(inbox!.Waiting);
        Assert.Equal("Bu yemek kimle yendi?", Assert.Single(inbox.Questions).Note);
    }

    [Fact]
    public async Task IkiMusavirAyniAndaKararVeremez()
    {
        var w = await SeedAsync();
        var id = await SendAsync(w, w.Company);
        var opened = await Service().GetAsync(w.Owner, id, Ct);   // ikisi de aynı sürümü açtı

        await Service().ApproveOneAsync(w.Staff, id, opened!.Version, Ct);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().RejectAsync(w.Owner, id, "Okunmuyor", opened.Version, Ct));

        Assert.StartsWith("Belge bu arada başka biri tarafından değiştirildi.", ex.Message, StringComparison.Ordinal);
        Assert.Equal(DocStatus.Approved, (await Service().GetAsync(w.Owner, id, Ct))!.Document.Status);
    }

    [Fact]
    public async Task EskiSayfadanVerilenKararAradakiSoruyuEzmez()
    {
        var w = await SeedAsync();
        var id = await SendAsync(w, w.Company);
        var opened = await Service().GetAsync(w.Owner, id, Ct);

        await Service().AskAsync(w.Staff, id, "Fatura var mı?", opened!.Version, Ct);
        // Soru → ret geçişi kurala uygun; yalnız sürüm denetimi durdurur.
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().RejectAsync(w.Owner, id, "Okunmuyor", opened.Version, Ct));

        Assert.StartsWith("Belge bu arada", ex.Message, StringComparison.Ordinal);
        var now = await Service().GetAsync(w.Owner, id, Ct);
        Assert.Equal(DocStatus.Question, now!.Document.Status);
        Assert.Equal("Fatura var mı?", now.Document.Note);
    }

    [Fact]
    public async Task MukerrerBelgeKuyruktaHataVerir()
    {
        var w = await SeedAsync();
        var data = Data(number: "0042");
        await SendAsync(w, w.Company, data);
        await SendAsync(w, w.Company, data);

        var inbox = await Service().QueueAsync(w.Owner, w.Company, Ct);

        Assert.All(inbox!.Waiting, r => Assert.Equal(new Issue(Level.Error, "Mükerrer olabilir"), r.Headline));
        Assert.All(inbox.Waiting, r => Assert.False(r.Ready));
    }

    [Fact]
    public async Task ListeYalnizFirmayiGoreneVeDurumaGoreSuzulur()
    {
        var w = await SeedAsync();
        var sent = await Service().CreateAsync(w.Client, w.Company, DocSource.Manual, Data(), submit: true, Ct);
        var draft = await Service().CreateAsync(w.Client, w.Company, DocSource.Manual, Data(), submit: false, Ct);
        await Service().CreateAsync(w.Owner, w.OtherCompany, DocSource.Manual, Data(), submit: true, Ct);

        var all = await Service().ListAsync(w.Client, w.Company, null, 100, Ct);
        Assert.Equal([draft, sent], all.Select(r => r.Document.Id));               // yeniden eskiye
        var drafts = await Service().ListAsync(w.Client, w.Company, DocStatus.Draft, 100, Ct);
        Assert.Equal(draft, Assert.Single(drafts).Document.Id);

        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ListAsync(w.Stranger, w.Company, null, 100, Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ListAsync(w.Client, w.OtherCompany, null, 100, Ct));
    }

    [Fact]
    public async Task MukellefSoruyuDuzeltipYenidenGonderir()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: true, Ct);
        await Service().AskAsync(w.Staff, id, "Tutar 1.250 olmalı", (await Service().GetAsync(w.Staff, id, Ct))!.Version, Ct);

        var asked = Assert.Single(await Service().ListAsync(w.Client, w.Company, DocStatus.Question, 10, Ct));
        Assert.Equal("Tutar 1.250 olmalı", asked.Document.Note);
        await Service().UpdateAsync(w.Client, id, Data(1250m), asked.Version, Ct);
        var fixedRow = Assert.Single(await Service().ListAsync(w.Client, w.Company, null, 10, Ct));
        await Service().SubmitAsync(w.Client, id, fixedRow.Version, Ct);

        var row = Assert.Single((await Service().QueueAsync(w.Owner, w.Company, Ct))!.Waiting);
        Assert.Equal(id, row.Id);
        Assert.Equal(1250m, (await Service().GetAsync(w.Owner, id, Ct))!.Document.Total);
    }

    [Fact]
    public async Task GonderilmisBelgeDuzeltilemezEskiSurumReddedilir()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: false, Ct);
        var v1 = Assert.Single(await Service().ListAsync(w.Client, w.Company, null, 10, Ct)).Version;
        await Service().UpdateAsync(w.Client, id, Data(1300m), v1, Ct);

        // Başka cihazdan eski sürümle düzeltme: ezilmez.
        var stale = await Assert.ThrowsAsync<DomainException>(() => Service().UpdateAsync(w.Client, id, Data(1400m), v1, Ct));
        Assert.StartsWith("Belge bu arada", stale.Message, StringComparison.Ordinal);

        var v2 = Assert.Single(await Service().ListAsync(w.Client, w.Company, null, 10, Ct)).Version;
        await Service().SubmitAsync(w.Client, id, v2, Ct);
        var v3 = Assert.Single(await Service().ListAsync(w.Client, w.Company, null, 10, Ct)).Version;
        await Assert.ThrowsAsync<DomainException>(() => Service().UpdateAsync(w.Client, id, Data(1500m), v3, Ct));
        Assert.Equal(1300m, (await Service().GetAsync(w.Owner, id, Ct))!.Document.Total);
    }

    [Fact]
    public async Task BaskaFirmaninBelgesiDuzeltilemezGonderilemez()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Owner, w.OtherCompany, DocSource.Manual, Data(), submit: false, Ct);
        var v = Assert.Single(await Service().ListAsync(w.Owner, w.OtherCompany, null, 10, Ct)).Version;

        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().UpdateAsync(w.Client, id, Data(1m), v, Ct));
        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().SubmitAsync(w.Stranger, id, v, Ct));
        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().SubmitAsync(w.Staff, id, v, Ct));  // atanmamış
        await Assert.ThrowsAsync<CompanyNotFoundException>(() =>
            Service().CreateAsync(w.Client, w.OtherCompany, DocSource.Manual, Data(), submit: true, Ct));
    }

    [Fact]
    public async Task AyniIstekKimligiyleTekrarGonderimCogaltmaz()
    {
        var w = await SeedAsync();
        var request = Guid.NewGuid();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: true, Ct, request);
        Assert.Equal(id, await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: true, Ct, request));
        Assert.Single(await Service().ListAsync(w.Client, w.Company, null, 10, Ct));

        // İstek kimliği kullanıcıya özel: başkasının aynı değeri yeni belge açar (var olan belge ne sızar ne ezilir).
        var other = await Service().CreateAsync(w.Owner, w.Company, DocSource.Ocr, Data(), true, Ct, request);
        Assert.NotEqual(id, other);
        // Aynı kullanıcı aynı isteği başka firmaya gönderemez.
        await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Owner, w.OtherCompany, DocSource.Ocr, Data(), true, Ct, request));
    }

    [Fact]
    public async Task DegisiklikYeniSurumuDondurur()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: false, Ct);
        var v1 = (await Service().GetAsync(w.Owner, id, Ct))!.Version;

        var v2 = await Service().UpdateAsync(w.Client, id, Data(1300m), v1, Ct);
        var v3 = await Service().SubmitAsync(w.Client, id, v2, Ct);
        var v4 = await Service().AskAsync(w.Staff, id, "Fiş okunmuyor", v3, Ct);

        Assert.Equal(v4, (await Service().GetAsync(w.Owner, id, Ct))!.Version);
        Assert.Equal(4, new[] { v1, v2, v3, v4 }.Distinct().Count());
    }

    [Fact]
    public async Task TaslakSilinirGonderilmisSilinmez()
    {
        var w = await SeedAsync();
        var draft = await Service().CreateAsync(w.Client, w.Company, DocSource.Manual, Data(), submit: false, Ct);
        var sent = await Service().CreateAsync(w.Client, w.Company, DocSource.Manual, Data(), submit: true, Ct);
        var rows = (await Service().ListAsync(w.Client, w.Company, null, 10, Ct)).ToDictionary(r => r.Document.Id, r => r.Version);

        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().DeleteAsync(w.Stranger, draft, rows[draft], Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().DeleteAsync(w.Client, draft, rows[draft] + 1, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().DeleteAsync(w.Client, sent, rows[sent], Ct));
        await Service().DeleteAsync(w.Client, draft, rows[draft], Ct);

        Assert.Equal(sent, Assert.Single(await Service().ListAsync(w.Client, w.Company, null, 10, Ct)).Document.Id);
    }

    [Fact]
    public async Task GoruntuYuklenirkenBelgeOnaylanirsaOnaylananGoruntuDegismez()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: true, Ct);
        var v1 = (await Service().GetAsync(w.Client, id, Ct))!.Version;
        var v2 = await Service().SaveImageAsync(w.Client, id, v1, Mizan.Tests.Shared.TestJpeg.Make(), Ct);

        // Yeni görüntü diske yazıldı, kayıttan önce müşavir v2'yi onayladı.
        _images.AfterSave = async () => { _images.AfterSave = null; await Service().ApproveOneAsync(w.Owner, id, v2, Ct); };
        await Assert.ThrowsAsync<DomainException>(() => Service().SaveImageAsync(w.Client, id, v2, Mizan.Tests.Shared.TestJpeg.Progressive(), Ct));

        Assert.Equal(Mizan.Tests.Shared.TestJpeg.Make(withMetadata: false), (await Service().ImageAsync(w.Owner, id, Ct))!.Data);
        Assert.Single(_images.Files);   // yarım kalan yükleme silindi
    }

    [Fact]
    public async Task GoruntuDegisinceEskisiTaslakSilininceGoruntusuSilinir()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: false, Ct);
        var v = (await Service().GetAsync(w.Client, id, Ct))!.Version;
        v = await Service().SaveImageAsync(w.Client, id, v, Mizan.Tests.Shared.TestJpeg.Make(), Ct);
        v = await Service().SaveImageAsync(w.Client, id, v, Mizan.Tests.Shared.TestJpeg.Progressive(), Ct);

        Assert.Equal(Mizan.Tests.Shared.TestJpeg.Progressive(withMetadata: false), Assert.Single(_images.Files).Value);

        await Service().DeleteAsync(w.Client, id, v, Ct);
        Assert.Empty(_images.Files);
    }

    [Fact]
    public async Task GoruntuMetaVeriAtilarakSaklanirSurumDegisirYalnizGorenOkur()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Client, w.Company, DocSource.Ocr, Data(), submit: true, Ct);
        var v1 = (await Service().GetAsync(w.Client, id, Ct))!.Version;

        var v2 = await Service().SaveImageAsync(w.Client, id, v1, Mizan.Tests.Shared.TestJpeg.Make(), Ct);

        Assert.NotEqual(v1, v2);
        Assert.Equal(Mizan.Tests.Shared.TestJpeg.Make(withMetadata: false), (await Service().ImageAsync(w.Staff, id, Ct))!.Data);
        Assert.True((await Service().GetAsync(w.Owner, id, Ct))!.Document.HasImage);
        Assert.Null(await Service().ImageAsync(w.Stranger, id, Ct));
        await Assert.ThrowsAsync<DocumentNotFoundException>(() => Service().SaveImageAsync(w.Stranger, id, v2, Mizan.Tests.Shared.TestJpeg.Make(), Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().SaveImageAsync(w.Client, id, v2, "<svg/>"u8.ToArray(), Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().SaveImageAsync(w.Client, id, v1, Mizan.Tests.Shared.TestJpeg.Make(), Ct)); // eski sürüm
    }
}
