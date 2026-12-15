using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Tests.Shared;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Toplu e-Fatura: yön firmanın VKN'sinden, belge doğrudan kuyruğa, mükerrer ve başka firmanın faturası alınmaz.
public class InvoiceImportServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private readonly MemoryImages images = new();

    private InvoiceImportService Service() => new(postgres.CreateContext(), new FakeTimeProvider(Now), images);

    private sealed record World(Guid Owner, Guid Member, Guid Stranger, Guid Company, string TaxId, Guid Other, Guid Staff, Guid OtherStaff);

    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var member = await NewUserAsync(db);
        var stranger = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var otherStaff = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        office.AddStaff(otherStaff);
        var company = Company.Create(office.Id, "Firma", NewVkn(), BookType.Balance, Now);
        var other = Company.Create(office.Id, "Diğer", NewVkn(), BookType.Balance, Now);
        company.AddMember(member);
        other.AddMember(stranger);
        company.AssignStaff(office, staff);
        db.Offices.Add(office);
        db.Companies.AddRange(company, other);
        await db.SaveChangesAsync(Ct);
        return new World(owner, member, stranger, company.Id, company.TaxId, other.Id, staff, otherStaff);
    }

    private static ImportFile File(string name, byte[] data) => new(name, () => new MemoryStream(data, writable: false));

    private async Task<List<Document>> DocsAsync(Guid companyId)
    {
        await using var db = postgres.CreateContext();
        return await db.Documents.AsNoTracking().Where(d => d.CompanyId == companyId).OrderBy(d => d.Number).ToListAsync(Ct);
    }

    [Fact]
    public async Task SatisVeAlisAyrilirBelgelerKuyrugaGider()
    {
        var w = await SeedAsync();
        var seller = NewVkn();
        var zip = TestFiles.Zip(
            ("alis.xml", TestFiles.Invoice(seller, w.TaxId, "A1", "AAAAAAAA-1111-2222-3333-444444444444")),
            ("satis.xml", TestFiles.Invoice(w.TaxId, seller, "S1", "bbbbbbbb-1111-2222-3333-444444444444")),
            ("not.txt", "x"u8.ToArray()));

        var result = await Service().ImportAsync(w.Member, w.Company, [File("indirme.zip", zip)], Ct);

        Assert.Equal((1, 1, 0, 1, false), (result.Sales, result.Purchases, result.Duplicates, result.Skipped, result.Truncated));
        Assert.Empty(result.Problems);
        var docs = await DocsAsync(w.Company);
        Assert.Equal(["A1", "S1"], docs.Select(d => d.Number));
        Assert.All(docs, d => Assert.Equal((DocStatus.Sent, DocSource.Xml, FileKind.Xml, w.Member, 120m), (d.Status, d.Source, d.FileKind, d.CreatedBy, d.Total)));
        var (purchase, sale) = (docs[0], docs[1]);
        Assert.Equal((Direction.Purchase, "Satıcı A.Ş.", seller, Payment.Bank), (purchase.Direction, purchase.PartyName, purchase.PartyTaxId, purchase.Payment));
        Assert.Equal((Direction.Sale, "Alıcı Ltd.", seller), (sale.Direction, sale.PartyName, sale.PartyTaxId));
        // Dosya saklanır, belgeye bağlıdır.
        Assert.All(docs, d => Assert.True(images.Files.ContainsKey((w.Company, d.Id, d.ImageId!.Value))));
        Assert.Equal(2, images.Files.Count);
    }

    [Fact]
    public async Task MukerrerVeBaskaFirmaninFaturasiAlinmaz()
    {
        var w = await SeedAsync();
        var seller = NewVkn();
        var first = TestFiles.Invoice(seller, w.TaxId, "A1", "cccccccc-1111-2222-3333-444444444444");
        await Service().ImportAsync(w.Owner, w.Company, [File("a.xml", first)], Ct);

        // Aynı ETTN büyük harfle; ETTN'siz aynı satıcı + no + tarih aynı yüklemede iki kez; başka firmanın faturası; bozuk XML.
        var again = TestFiles.Invoice(seller, w.TaxId, "A1", "CCCCCCCC-1111-2222-3333-444444444444");
        var noEttn = TestFiles.Invoice(seller, w.TaxId, "B7");
        var foreign = TestFiles.Invoice(seller, NewVkn(), "Z9", "dddddddd-1111-2222-3333-444444444444");
        var result = await Service().ImportAsync(w.Owner, w.Company,
            [File("tekrar.xml", again), File("b1.xml", noEttn), File("b2.xml", noEttn), File("yabanci.xml", foreign),
             File("bozuk.xml", "<Invoice>"u8.ToArray())], Ct);

        Assert.Equal((0, 1, 2), (result.Sales, result.Purchases, result.Duplicates));
        Assert.Equal(
            [("yabanci.xml", "Fatura bu firmanın değil: satıcı ya da alıcı vergi numarası firmanınkiyle aynı değil."),
             ("bozuk.xml", "Dosya e-Fatura ya da e-Arşiv XML'i (UBL-TR) değil ya da bozuk.")],
            result.Problems.Select(p => (p.File, p.Message)));
        Assert.Equal(["A1", "B7"], (await DocsAsync(w.Company)).Select(d => d.Number));
        Assert.Equal(2, images.Files.Count);
    }

    [Fact]
    public async Task ReddedilenFaturaYenidenYuklenir()
    {
        var w = await SeedAsync();
        var xml = TestFiles.Invoice(NewVkn(), w.TaxId, "R1", "eeeeeeee-1111-2222-3333-444444444444");
        await Service().ImportAsync(w.Member, w.Company, [File("a.xml", xml)], Ct);
        await using (var db = postgres.CreateContext())
        {
            var doc = await db.Documents.SingleAsync(d => d.CompanyId == w.Company, Ct);
            doc.Reject(w.Owner, "Yanlış firma", Now);
            await db.SaveChangesAsync(Ct);
        }

        var result = await Service().ImportAsync(w.Member, w.Company, [File("a.xml", xml)], Ct);
        Assert.Equal((1, 0), (result.Purchases, result.Duplicates));
    }

    [Fact]
    public async Task AyniAndaIkiYuklemeFaturayiIkiKezYazmaz()
    {
        var w = await SeedAsync();
        var xml = TestFiles.Invoice(NewVkn(), w.TaxId, "A1", "eeeeeeee-1111-2222-3333-444444444444");
        // İlk yükleme dosyayı yazıp kaydetmeden önce ikincisi başlar: denetimi ilkinin kaydından önce yaparsa çift yazar.
        Task<InvoiceImportResult>? second = null;
        images.AfterSave = async () =>
        {
            images.AfterSave = null;
            second = new InvoiceImportService(postgres.CreateContext(), new FakeTimeProvider(Now), new MemoryImages())
                .ImportAsync(w.Owner, w.Company, [File("b.xml", xml)], Ct);
            await Task.WhenAny(second, Task.Delay(500, Ct));
        };

        var first = await Service().ImportAsync(w.Member, w.Company, [File("a.xml", xml)], Ct);
        var other = await second!;

        Assert.Equal((1, 0), (first.Purchases, first.Duplicates));
        Assert.Equal((0, 1), (other.Purchases, other.Duplicates));
        Assert.Single(await DocsAsync(w.Company));
    }

    [Fact]
    public async Task GorulemeyenFirmayaYuklenmez()
    {
        var w = await SeedAsync();
        var xml = TestFiles.Invoice(NewVkn(), w.TaxId, "X1");
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ImportAsync(w.Stranger, w.Company, [File("a.xml", xml)], Ct));
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ImportAsync(w.Member, w.Other, [File("a.xml", xml)], Ct));
        // Bürodaki atanmamış çalışan firmayı görmez.
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ImportAsync(w.OtherStaff, w.Company, [File("a.xml", xml)], Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().ImportAsync(w.Member, w.Company, [], Ct));
        Assert.Empty(await DocsAsync(w.Company));
        Assert.Empty(images.Files);
    }

    [Fact]
    public async Task SahipVeAtanmisCalisanYukler()
    {
        var w = await SeedAsync();
        var seller = NewVkn();
        var byStaff = await Service().ImportAsync(w.Staff, w.Company, [File("a.xml", TestFiles.Invoice(seller, w.TaxId, "C1"))], Ct);
        var byOwner = await Service().ImportAsync(w.Owner, w.Company, [File("b.xml", TestFiles.Invoice(seller, w.TaxId, "C2"))], Ct);
        Assert.Equal((1, 1), (byStaff.Purchases, byOwner.Purchases));
        Assert.Equal(2, (await DocsAsync(w.Company)).Count);
    }
}
