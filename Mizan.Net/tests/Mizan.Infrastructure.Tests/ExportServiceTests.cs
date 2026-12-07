using System.IO.Compression;
using System.Text;
using System.Xml.Linq;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Exports;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Aktarım: yalnız firmanın müşaviri indirir; ay ve durum süzgeci; ayarı yalnız büro sahibi değiştirir.
public class ExportServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private static readonly DateOnly May = new(2026, 5, 1);

    private readonly FakeTimeProvider _clock = new(Now);

    private ExportService Exports() => new(postgres.CreateContext(), _clock);

    private DocumentService Documents() =>
        new(postgres.CreateContext(), _clock, new MemoryImages(), new DocumentReader(NullLogger<DocumentReader>.Instance, TestOcr.Recognizer));

    private sealed record World(Guid Owner, Guid Staff, Guid Client, Guid Stranger, Guid Office, Guid Company, Guid OtherCompany);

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
        return new World(owner, staff, client, stranger, office.Id, company.Id, other.Id);
    }

    private static DocumentData Data(DateOnly date, decimal gross = 1200m, Direction direction = Direction.Purchase, string number = "F-1") =>
        new(direction, DocType.EInvoice, "Selçuk Ecza", "7420442321", null, number, null, null, date,
            [VatLine.FromGross(20, gross)], gross, Payment.Credit, Category.Other);

    /// <summary>Belgeyi gönderip onaylar.</summary>
    private async Task<Guid> ApprovedAsync(World w, DocumentData data)
    {
        var id = await Documents().CreateAsync(w.Client, w.Company, DocSource.Manual, data, submit: true, Ct);
        var view = await Documents().GetAsync(w.Owner, id, Ct);
        await Documents().ApproveOneAsync(w.Owner, id, view!.Version, Ct);
        return id;
    }

    private static List<string[]> Csv(ExportFile f) =>
        [.. Encoding.UTF8.GetString(f.Data, 3, f.Data.Length - 3).Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => l.Split(';'))];

    [Fact]
    public async Task YalnizFirmaninMusaviriAktarir()
    {
        var w = await SeedAsync();
        await ApprovedAsync(w, Data(new DateOnly(2026, 5, 9)));

        Assert.NotNull(await Exports().BuildAsync(w.Owner, w.Company, ExportKind.Journal, ExportFormat.Xlsx, May, false, Ct));
        Assert.NotNull(await Exports().BuildAsync(w.Staff, w.Company, ExportKind.VatList, ExportFormat.Csv, May, false, Ct));
        Assert.Null(await Exports().BuildAsync(w.Client, w.Company, ExportKind.Journal, ExportFormat.Xlsx, May, false, Ct));
        Assert.Null(await Exports().BuildAsync(w.Stranger, w.Company, ExportKind.Journal, ExportFormat.Xlsx, May, false, Ct));
        Assert.Null(await Exports().BuildAsync(w.Staff, w.OtherCompany, ExportKind.Journal, ExportFormat.Xlsx, May, false, Ct)); // atanmamış
        Assert.Null(await Exports().SummaryAsync(w.Client, w.Company, May, Ct));
        Assert.Null(await Exports().MarkExportedAsync(w.Client, w.Company, May, Now, Ct));
        Assert.Null(await Exports().MarkExportedAsync(w.Stranger, w.Company, May, Now, Ct));
        Assert.Null(await Exports().MarkExportedAsync(w.Staff, w.OtherCompany, May, Now, Ct));
        Assert.Null(await Exports().SummaryAsync(w.Staff, w.OtherCompany, May, Ct));
        Assert.Null(await Exports().BuildAsync(w.Owner, w.Company, (ExportKind)9, ExportFormat.Xlsx, May, false, Ct));
    }

    [Fact]
    public async Task AyVeDurumSuzulurAktarilanIsaretlenir()
    {
        var w = await SeedAsync();
        var may = await ApprovedAsync(w, Data(new DateOnly(2026, 5, 9), number: "MAY"));
        await ApprovedAsync(w, Data(new DateOnly(2026, 6, 1), number: "JUN"));
        await Documents().CreateAsync(w.Client, w.Company, DocSource.Manual, Data(new DateOnly(2026, 5, 10), number: "WAIT"), submit: true, Ct);

        var summary = await Exports().SummaryAsync(w.Owner, w.Company, new DateOnly(2026, 5, 20), Ct);
        Assert.Equal((1, 0, 1, 1), (summary!.Approved, summary.Exported, summary.Waiting, summary.Purchases));

        var rows = Csv((await Exports().BuildAsync(w.Owner, w.Company, ExportKind.Invoices, ExportFormat.Csv, May, false, Ct))!);
        Assert.Equal("MAY", Assert.Single(rows.Skip(1))[1]);

        Assert.Equal(1, await Exports().MarkExportedAsync(w.Owner, w.Company, May, Now, Ct));
        Assert.Equal(DocStatus.Exported, (await Documents().GetAsync(w.Owner, may, Ct))!.Document.Status);

        // Aktarılan bir daha gelmez (istenmedikçe); KDV listesi dönemin bütün kayıtlı alışlarını alır.
        Assert.Single(Csv((await Exports().BuildAsync(w.Owner, w.Company, ExportKind.Invoices, ExportFormat.Csv, May, false, Ct))!));
        Assert.Equal(2, Csv((await Exports().BuildAsync(w.Owner, w.Company, ExportKind.Invoices, ExportFormat.Csv, May, true, Ct))!).Count);
        var vat = Csv((await Exports().BuildAsync(w.Owner, w.Company, ExportKind.VatList, ExportFormat.Csv, May, false, Ct))!);
        Assert.Equal("2026/05", vat[1][13]);
    }

    [Fact]
    public async Task SayfaAcildiktanSonraOnaylananIsaretlenmez()
    {
        var w = await SeedAsync();
        await ApprovedAsync(w, Data(new DateOnly(2026, 5, 9)));
        var seen = _clock.GetUtcNow();
        _clock.Advance(TimeSpan.FromMinutes(5));
        await ApprovedAsync(w, Data(new DateOnly(2026, 5, 10), number: "F-2"));

        Assert.Equal(1, await Exports().MarkExportedAsync(w.Owner, w.Company, May, seen, Ct));
        Assert.Equal(1, (await Exports().SummaryAsync(w.Owner, w.Company, May, Ct))!.Approved);
    }

    [Fact]
    public async Task BuronunAyariKullanilirAyariYalnizSahipDegistirir()
    {
        var w = await SeedAsync();
        await ApprovedAsync(w, Data(new DateOnly(2026, 5, 9)));
        var settings = ExportSettings.Default with
        {
            Journal = JournalLayout.FisAktarim with
            {
                Columns = [new(JournalField.Account, "HESAP")],
                Cp1254 = false,
                AccountMap = new Dictionary<string, string> { ["191"] = "191.08" },
            },
        };

        Assert.Null(await Exports().SettingsAsync(w.Staff, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Exports().SaveSettingsAsync(w.Staff, w.Office, settings, Ct));
        var other = await SeedAsync(); // başka büronun sahibi
        await Assert.ThrowsAsync<DomainException>(() => Exports().SaveSettingsAsync(other.Owner, w.Office, settings, Ct));
        Assert.NotEqual(w.Office, (await Exports().SettingsAsync(other.Owner, Ct))!.OfficeId);
        await Exports().SaveSettingsAsync(w.Owner, w.Office, settings, Ct);

        var saved = await Exports().SettingsAsync(w.Owner, Ct);
        Assert.Equal(settings.Encode(), saved!.Settings.Encode());
        var csv = Csv((await Exports().BuildAsync(w.Staff, w.Company, ExportKind.Journal, ExportFormat.Csv, May, false, Ct))!);
        Assert.Equal(["HESAP"], csv[0]);
        Assert.Contains(["191.08"], csv);

        await Exports().SaveSettingsAsync(w.Owner, w.Office, ExportSettings.Default, Ct);
        await using var db = postgres.CreateContext();
        Assert.Null((await db.Offices.FindAsync([w.Office], Ct))!.ExportSettings); // varsayılan saklanmaz
    }

    [Fact]
    public async Task ExcelDosyasiGecerliVeFormulYok()
    {
        var w = await SeedAsync();
        await ApprovedAsync(w, Data(new DateOnly(2026, 5, 9)) with { PartyName = "=HYPERLINK(\"x\")\u0001" });

        var file = (await Exports().BuildAsync(w.Owner, w.Company, ExportKind.Invoices, ExportFormat.Xlsx, May, false, Ct))!;
        Assert.Equal("faturalar-2026-05.xlsx", file.Name);

        using var zip = new ZipArchive(new MemoryStream(file.Data));
        Assert.NotNull(zip.GetEntry("[Content_Types].xml"));
        using var stream = zip.GetEntry("xl/worksheets/sheet1.xml")!.Open();
        var sheet = XDocument.Load(stream);
        XNamespace ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
        Assert.Empty(sheet.Descendants(ns + "f"));
        var party = sheet.Descendants(ns + "c").Single(c => (string?)c.Attribute("r") == "E2");
        Assert.Equal("inlineStr", (string?)party.Attribute("t"));
        Assert.Equal("=HYPERLINK(\"x\")", party.Value);
        var amount = sheet.Descendants(ns + "c").Single(c => (string?)c.Attribute("r") == "H2");
        Assert.Null(amount.Attribute("t"));
        Assert.Equal(1000m, decimal.Parse(amount.Value, System.Globalization.CultureInfo.InvariantCulture));
    }

    [Fact]
    public async Task YevmiyeBirdenCokDosyayaBolununceZip()
    {
        var w = await SeedAsync();
        for (var i = 0; i < 3; i++) await ApprovedAsync(w, Data(new DateOnly(2026, 5, 1 + i), number: $"N{i}"));
        await using (var db = postgres.CreateContext())
        {
            var office = (await db.Offices.FindAsync([w.Office], Ct))!;
            office.SetExports(ExportSettings.Default with { Journal = JournalLayout.FisAktarim with { MaxFis = 2 } });
            await db.SaveChangesAsync(Ct);
        }

        var file = (await Exports().BuildAsync(w.Owner, w.Company, ExportKind.Journal, ExportFormat.Xlsx, May, false, Ct))!;

        Assert.Equal("yevmiye-2026-05.zip", file.Name);
        using var zip = new ZipArchive(new MemoryStream(file.Data));
        Assert.Equal(["yevmiye-2026-05-1.xlsx", "yevmiye-2026-05-2.xlsx"], zip.Entries.Select(e => e.Name));
    }
}
