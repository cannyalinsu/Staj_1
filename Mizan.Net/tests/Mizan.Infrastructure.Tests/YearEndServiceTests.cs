using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Books;
using Mizan.Infrastructure.Companies;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Dönem sonu: kapanışı yalnız büro sahibi yapar ve geri alır, yıllar sırayla kapanır, kapanmış yılın kilidi geri çekilmez,
// kapanış fişi tek tek değişmez; kur değerlemesi kilitli döneme yazılmaz.
public class YearEndServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _clock = new(Now);

    private YearEndService Service()
    {
        var db = postgres.CreateContext();
        return new YearEndService(db, new BooksService(db, _clock), _clock);
    }

    private JournalService Journal() => new(postgres.CreateContext(), _clock);

    private sealed record World(Guid Owner, Guid Staff, Guid Member, Guid Stranger, Guid Company, Guid OtherStaff);

    private async Task<World> SeedAsync(BookType bookType = BookType.Balance)
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var member = await NewUserAsync(db);
        var stranger = await NewUserAsync(db);
        var otherStaff = await NewUserAsync(db);
        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        office.AddStaff(otherStaff);
        var company = Company.Create(office.Id, "Firma", NewVkn(), bookType, Now);
        company.AssignStaff(office, staff);
        company.AddMember(member);
        db.Offices.Add(office);
        db.Companies.Add(company);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, member, stranger, company.Id, otherStaff);
    }

    private Task<Guid> FisAsync(World w, DateOnly date, string debit, string credit, decimal amount) =>
        Journal().CreateAsync(w.Owner, w.Company, new ManualInput(date, "Kayıt", [new(debit, amount, 0, ""), new(credit, 0, amount, "")]), Ct);

    private async Task SeedYearAsync(World w, int year)
    {
        await FisAsync(w, new DateOnly(year, 1, 2), "100", "500", 10_000m);
        await FisAsync(w, new DateOnly(year, 5, 10), "120", "600", 5_000m);
        await FisAsync(w, new DateOnly(year, 7, 20), "770", "100", 2_000m);
    }

    private async Task<Dictionary<string, decimal>> BalancesAsync(World w, int year)
    {
        IReadOnlyList<TrialRow> rows = [];
        await new BooksService(postgres.CreateContext(), _clock).LoadAsync(w.Owner, w.Company, Ct, d =>
            rows = Ledger.TrialBalance(Ledger.Journal(d.Documents, d.Assets, d.Company, new(), new DateOnly(year, 1, 1), new DateOnly(year, 12, 31),
                d.Employees, d.Moves, d.ManualEntries)));
        return rows.Where(r => r.Balance != 0).ToDictionary(r => r.Account, r => r.Balance, StringComparer.Ordinal);
    }

    [Fact]
    public async Task BuroSahibiKapatirAcilisYeniYilaGecerGeriAlir()
    {
        var w = await SeedAsync();
        await SeedYearAsync(w, 2025);

        var preview = (await Service().StatusAsync(w.Staff, w.Company, 2025, null, Ct))!;
        Assert.False(preview.Closed);
        Assert.Null(preview.Blocker);
        Assert.Equal((3_000m, 5), (preview.Plan!.Net, preview.Plan.Entries.Count));

        // Çalışan önizler ama kapatamaz; mükellef ve yabancı firmayı görmez.
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Staff, w.Company, 2025, null, Ct));
        foreach (var outsider in new[] { w.Member, w.Stranger, w.OtherStaff })
        {
            Assert.Null(await Service().StatusAsync(outsider, w.Company, 2025, null, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().CloseAsync(outsider, w.Company, 2025, null, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().UndoAsync(outsider, w.Company, 2025, Ct));
        }

        Assert.Equal(5, await Service().CloseAsync(w.Owner, w.Company, 2025, null, Ct));
        var closed = (await Service().StatusAsync(w.Owner, w.Company, 2025, null, Ct))!;
        Assert.True(closed.Closed);
        Assert.Empty(closed.Stale);
        Assert.Equal(new DateOnly(2025, 12, 31), closed.LockedThrough);
        Assert.Equal([ManualKind.YearEnd, ManualKind.YearEnd, ManualKind.YearEnd, ManualKind.Closing, ManualKind.Opening],
            closed.Entries.Select(e => e.Kind));
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Owner, w.Company, 2025, null, Ct));

        // Yeni yıl açılış bakiyeleriyle başlar; 2025 mizanı kapanışla sıfırlanır.
        Assert.Equal(new Dictionary<string, decimal>(StringComparer.Ordinal)
        {
            ["100"] = 8_000m, ["120"] = 5_000m, ["500"] = -10_000m, ["590"] = -3_000m,
        }, await BalancesAsync(w, 2026));
        Assert.Empty(await BalancesAsync(w, 2025));

        // Açılış fişi (kilitsiz 2026'da) tek tek değişmez, silinmez.
        var opening = closed.Entries[^1].Id;
        var view = (await Journal().GetAsync(w.Owner, opening, Ct))!;
        Assert.Equal(ManualKind.Opening, view.Entry.Kind);
        await Assert.ThrowsAsync<DomainException>(() => Journal().DeleteAsync(w.Owner, opening, view.Version, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Journal().UpdateAsync(w.Owner, opening,
            new ManualInput(new DateOnly(2026, 1, 1), "x", [new("100", 1, 0, ""), new("500", 0, 1, "")]), view.Version, Ct));

        // Kapanmış yılın kilidi geri çekilmez ya da kaldırılmaz; ileri alınabilir.
        await Assert.ThrowsAsync<DomainException>(() => Journal().SetLockAsync(w.Owner, w.Company, new DateOnly(2025, 11, 30), Ct));
        await Assert.ThrowsAsync<DomainException>(() => Journal().SetLockAsync(w.Owner, w.Company, null, Ct));
        await Journal().SetLockAsync(w.Owner, w.Company, new DateOnly(2026, 3, 31), Ct);

        // Geri alma: kilit ertesi yıla geçmişse önce 31.12'ye çekilir; geri alınca Aralık açılır.
        await Assert.ThrowsAsync<DomainException>(() => Service().UndoAsync(w.Owner, w.Company, 2025, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().UndoAsync(w.Staff, w.Company, 2025, Ct));
        await Journal().SetLockAsync(w.Owner, w.Company, new DateOnly(2025, 12, 31), Ct);
        await Service().UndoAsync(w.Owner, w.Company, 2025, Ct);

        var reopened = (await Service().StatusAsync(w.Owner, w.Company, 2025, null, Ct))!;
        Assert.False(reopened.Closed);
        Assert.Equal(new DateOnly(2025, 11, 30), reopened.LockedThrough);
        Assert.Empty((await Journal().ListAsync(w.Owner, w.Company, 2026, Ct))!);
        Assert.Equal(3, (await Journal().ListAsync(w.Owner, w.Company, 2025, Ct))!.Count);
        await Assert.ThrowsAsync<DomainException>(() => Service().UndoAsync(w.Owner, w.Company, 2025, Ct));
    }

    [Fact]
    public async Task YillarSiraylaKapanirSiraylaGeriAlinir()
    {
        var w = await SeedAsync();
        await SeedYearAsync(w, 2024);
        await SeedYearAsync(w, 2025);

        var ex = await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Owner, w.Company, 2025, null, Ct));
        Assert.Contains("Önce 2024", ex.Message, StringComparison.Ordinal);
        await Service().CloseAsync(w.Owner, w.Company, 2024, null, Ct);
        await Service().CloseAsync(w.Owner, w.Company, 2025, null, Ct);

        // 2024 açılışı 2025 kapanışına girdi: 590 iki yılın kârı (2024 kârı 590'da duruyor, 570'e aktarım elle).
        Assert.Equal(new Dictionary<string, decimal>(StringComparer.Ordinal)
        {
            ["100"] = 16_000m, ["120"] = 10_000m, ["500"] = -20_000m, ["590"] = -6_000m,
        }, await BalancesAsync(w, 2026));

        ex = await Assert.ThrowsAsync<DomainException>(() => Service().UndoAsync(w.Owner, w.Company, 2024, Ct));
        Assert.Contains("Önce 2025", ex.Message, StringComparison.Ordinal);
    }

    [Fact]
    public async Task BitmemisYilVeIsletmeDefteriKapanmaz()
    {
        var w = await SeedAsync();
        await SeedYearAsync(w, 2026);
        var status = (await Service().StatusAsync(w.Owner, w.Company, 2026, null, Ct))!;
        Assert.Contains("henüz bitmedi", status.Blocker, StringComparison.Ordinal);
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Owner, w.Company, 2026, null, Ct));

        var book = await SeedAsync(BookType.Business);
        await SeedYearAsync(book, 2025);
        Assert.Contains("bilanço esasında", (await Service().StatusAsync(book.Owner, book.Company, 2025, null, Ct))!.Blocker, StringComparison.Ordinal);
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(book.Owner, book.Company, 2025, null, Ct));
    }

    [Fact]
    public async Task KapanistanSonraDegisenKayitGosterilirSonrakiYiliDurdurur()
    {
        var w = await SeedAsync();
        await SeedYearAsync(w, 2025);
        await Service().CloseAsync(w.Owner, w.Company, 2025, null, Ct);

        // Kilidi aşan bir değişiklik (mobil yan kayıt gibi): kapanış bakiyeleri artık sıfırlamıyor.
        await using (var db = postgres.CreateContext())
        {
            db.ManualEntries.Add(ManualEntry.Create(w.Company, new DateOnly(2025, 8, 1), "Sonradan", [new("770", 50, 0, ""), new("100", 0, 50, "")],
                w.Owner, Now));
            await db.SaveChangesAsync(Ct);
        }
        var status = (await Service().StatusAsync(w.Owner, w.Company, 2025, null, Ct))!;
        Assert.Equal(["100", "770"], status.Stale.Select(r => r.Account));

        _clock.SetUtcNow(new DateTimeOffset(2027, 1, 10, 9, 0, 0, TimeSpan.Zero));
        await FisAsync(w, new DateOnly(2026, 3, 1), "100", "600", 100m);
        var next = (await Service().StatusAsync(w.Owner, w.Company, 2026, null, Ct))!;
        Assert.Contains("2025 kapanışından sonra kayıt değişmiş", next.Blocker, StringComparison.Ordinal);
        await Assert.ThrowsAsync<DomainException>(() => Service().CloseAsync(w.Owner, w.Company, 2026, null, Ct));
    }

    [Fact]
    public async Task KurDegerlemesiFisYazarKilitliDonemeYazmaz()
    {
        var w = await SeedAsync();
        await FisAsync(w, new DateOnly(2026, 11, 2), "102.02", "500", 34_000m);   // 1.000 USD, 34,00'dan

        var id = await Service().RevalueAsync(w.Staff, w.Company, new DateOnly(2026, 11, 30), [new FxItem("102.02", "USD", 1_000m, 35.25m)], Ct);
        var fis = (await Journal().GetAsync(w.Owner, id, Ct))!.Entry;
        Assert.Equal((ManualKind.Manual, "Kur değerlemesi 30.11.2026"), (fis.Kind, fis.Description));
        Assert.Equal([("102.02", 1_250m, 0m), ("646", 0m, 1_250m)], fis.Lines.Select(l => (l.Account, l.Debit, l.Credit)));

        // Değerleme sonrası bakiye kura eşit: ikinci değerleme fark bulmaz.
        await Assert.ThrowsAsync<DomainException>(() =>
            Service().RevalueAsync(w.Owner, w.Company, new DateOnly(2026, 11, 30), [new FxItem("102.02", "USD", 1_000m, 35.25m)], Ct));

        await Journal().SetLockAsync(w.Owner, w.Company, new DateOnly(2026, 11, 30), Ct);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().RevalueAsync(w.Owner, w.Company, new DateOnly(2026, 11, 30), [new FxItem("102.02", "USD", 1_000m, 36m)], Ct));
        Assert.Contains("kilitli", ex.Message, StringComparison.Ordinal);
        foreach (var outsider in new[] { w.Member, w.Stranger, w.OtherStaff })
            await Assert.ThrowsAsync<CompanyNotFoundException>(() =>
                Service().RevalueAsync(outsider, w.Company, new DateOnly(2026, 12, 31), [new FxItem("102.02", "USD", 1_000m, 36m)], Ct));
    }

    [Fact]
    public async Task KapanmisYildaAracVeDefterTuruDegismez()
    {
        var w = await SeedAsync();
        await SeedYearAsync(w, 2025);
        await Service().CloseAsync(w.Owner, w.Company, 2025, null, Ct);

        var companies = new CompanyService(postgres.CreateContext(), _clock);
        var detail = (await companies.GetAsync(w.Staff, w.Company, Ct))!;
        CompanyInput With(bool hasCar, BookType type) => new(detail.Name, detail.TaxId, type, hasCar, detail.Address, detail.TaxOffice);

        // Çalışan da sahip de kilitliyken aracı ya da defter türünü değiştiremez: kapatılmış yılın kayıtları değişirdi.
        var ex = await Assert.ThrowsAsync<DomainException>(() => companies.UpdateAsync(w.Staff, w.Company, With(!detail.HasCar, detail.BookType), detail.Version, Ct));
        Assert.Contains("kilitli", ex.Message, StringComparison.Ordinal);
        await Assert.ThrowsAsync<DomainException>(() => companies.UpdateAsync(w.Owner, w.Company, With(detail.HasCar, BookType.Business), detail.Version, Ct));
        Assert.Empty((await Service().StatusAsync(w.Owner, w.Company, 2025, null, Ct))!.Stale);

        // Diğer alanlar değişebilir.
        await new CompanyService(postgres.CreateContext(), _clock).UpdateAsync(w.Staff, w.Company,
            With(detail.HasCar, detail.BookType) with { Name = "Yeni Ad" }, detail.Version, Ct);
        Assert.Equal("Yeni Ad", (await companies.GetAsync(w.Owner, w.Company, Ct))!.Name);
    }
}
