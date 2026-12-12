using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Banking;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Banking;
using Mizan.Infrastructure.Books;
using Mizan.Infrastructure.Companies;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Banka ekstresi: yalnız firmanın müşavirleri; tekrar yükleme çoğaltmaz; fişe dönüşme, kilit, yoksayma, fiş silinince geri gelme.
public class BankServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _clock = new(Now);

    private BankService Service() => new(postgres.CreateContext(), _clock);
    private JournalService Journal() => new(postgres.CreateContext(), _clock);

    private sealed record World(Guid Owner, Guid Staff, Guid OtherStaff, Guid Member, Guid Stranger, Guid Company);

    private async Task<World> SeedAsync(bool withMember = true)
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
        if (withMember) company.AddMember(member);
        db.Offices.Add(office);
        db.Companies.Add(company);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, otherStaff, member, stranger, company.Id);
    }

    private static byte[] Csv(params string[] lines) =>
        Encoding.UTF8.GetBytes("Tarih;Açıklama;Tutar;Bakiye\n" + string.Join('\n', lines) + "\n");

    private static readonly byte[] November = Csv(
        "01.11.2026;EFT ÜCRETİ 111;-8,50;991,50",
        "03.11.2026;GELEN EFT ALFA TICARET;12.000,00;12.991,50",
        "04.11.2026;KİRA ÖDEMESİ;-15.000,00;-2.008,50");

    private static BankPostItem Item(BankLineRow r, string? account = null) => new(r.Id, r.Version, account);

    private async Task<IReadOnlyList<BankLineRow>> PendingAsync(World w) =>
        (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Pending, Ct))!.Lines;

    [Fact]
    public async Task YalnizMusavirlerGorurVeYukler()
    {
        var w = await SeedAsync();
        Assert.NotNull(await Service().OverviewAsync(w.Staff, w.Company, BankLineStatus.Pending, Ct));
        foreach (var outsider in new[] { w.OtherStaff, w.Member, w.Stranger })
        {
            Assert.Null(await Service().OverviewAsync(outsider, w.Company, BankLineStatus.Pending, Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().ImportAsync(outsider, w.Company, "102.01", "a.csv", November, Ct));
        }
        var lines = await PendingAsync(w);
        Assert.Empty(lines);
        // Başkasının firmasındaki hareket bu firmanın kimliğiyle işlenemez.
        await Service().ImportAsync(w.Owner, w.Company, "102.01", "a.csv", November, Ct);
        var other = await SeedAsync();
        var foreign = (await PendingAsync(w))[0];
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().PostAsync(other.Owner, w.Company, [Item(foreign, "770")], Ct));
        var r = await Service().PostAsync(other.Owner, other.Company, [Item(foreign, "770")], Ct);
        Assert.Equal(0, r.Done);
        Assert.Equal(0, (await Service().IgnoreAsync(other.Owner, other.Company, [Item(foreign)], Ct)).Done);
        Assert.Equal(BankLineStatus.Pending, (await PendingAsync(w))[0].Status);

        // Firmayı görmeyen ya da müşaviri olmayan hiçbir işlemi yapamaz; başka firmanın ekstresi silinemez.
        var statementId = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Pending, Ct))!.Statements[0].Id;
        foreach (var outsider in new[] { w.OtherStaff, w.Member, w.Stranger, other.Owner })
        {
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().PostAsync(outsider, w.Company, [Item(foreign, "770")], Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().IgnoreAsync(outsider, w.Company, [Item(foreign)], Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().RestoreAsync(outsider, w.Company, [Item(foreign)], Ct));
            await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().DeleteStatementAsync(outsider, w.Company, statementId, Ct));
        }
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().DeleteStatementAsync(other.Owner, other.Company, statementId, Ct));

        // Yoksayılan hareket başka firmanın kimliğiyle geri alınamaz.
        Assert.Equal(1, (await Service().IgnoreAsync(w.Owner, w.Company, [Item(foreign)], Ct)).Done);
        var ignored = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Ignored, Ct))!.Lines.Single(l => l.Id == foreign.Id);
        Assert.Equal(0, (await Service().RestoreAsync(other.Owner, other.Company, [Item(ignored)], Ct)).Done);
        Assert.Contains((await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Ignored, Ct))!.Lines, l => l.Id == foreign.Id);
    }

    [Fact]
    public async Task OrtusenEkstreHareketleriBirKezEkler()
    {
        var w = await SeedAsync();
        var first = await Service().ImportAsync(w.Staff, w.Company, "102.01", "kasim.csv", November, Ct);
        Assert.Equal((3, 0), (first.Added, first.Duplicates));

        var again = await Service().ImportAsync(w.Staff, w.Company, "102.01", "kasim.csv", November, Ct);
        Assert.Equal((0, 3), (again.Added, again.Duplicates));

        var overlap = await Service().ImportAsync(w.Owner, w.Company, "102.01", "kasim-2.csv", Csv(
            "04.11.2026;KİRA ÖDEMESİ;-15.000,00;-2.008,50",
            "05.11.2026;POS SATIŞ;2.000,00;-8,50",
            "bozuk;x;1,00;"), Ct);
        Assert.Equal((1, 1), (overlap.Added, overlap.Duplicates));
        Assert.Equal("tarih okunamadı (bozuk)", Assert.Single(overlap.Problems).Reason);

        var view = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Pending, Ct))!;
        Assert.Equal(4, view.Count);
        Assert.Equal(["kasim-2.csv", "kasim.csv"], view.Statements.Select(s => s.FileName));
        Assert.Equal((1, new DateOnly(2026, 11, 5)), (view.Statements[0].LineCount, view.Statements[0].LastDate!.Value));
        Assert.Equal("102.01", view.DefaultAccount);
        Assert.Equal(["770", null, null, "108"], view.Lines.Select(l => l.Suggestion.Account));

        await Assert.ThrowsAsync<DomainException>(() => Service().ImportAsync(w.Owner, w.Company, "100", "a.csv", November, Ct));
        await Assert.ThrowsAsync<DomainException>(() => Service().ImportAsync(w.Owner, w.Company, "102", "a.csv", Csv(), Ct));
    }

    [Fact]
    public async Task FiseDonusurDefterKilidiVeFisSilinceGeriGelir()
    {
        var w = await SeedAsync();
        await Service().ImportAsync(w.Owner, w.Company, "102.01", "kasim.csv", November, Ct);
        var lines = await PendingAsync(w);

        // Ücret öneriyle (770), kira elle yazılan hesapla, gelen EFT hesapsız (atlanır).
        var result = await Service().PostAsync(w.Staff, w.Company, [Item(lines[0]), Item(lines[2], " 770.01 "), Item(lines[1])], Ct);
        Assert.Equal(2, result.Done);
        Assert.Contains("karşı hesap yazılmadı", Assert.Single(result.Problems), StringComparison.Ordinal);

        var entries = (await Journal().ListAsync(w.Owner, w.Company, 2026, Ct))!;
        Assert.Equal([("EFT ÜCRETİ 111", 8.5m), ("KİRA ÖDEMESİ", 15000m)], entries.Select(e => (e.Description, e.Total)));
        var rent = (await Journal().GetAsync(w.Owner, entries[1].Id, Ct))!;
        Assert.Equal([("770.01", 15000m, 0m), ("102.01", 0m, 15000m)], rent.Entry.Lines.Select(l => (l.Account, l.Debit, l.Credit)));

        var posted = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Posted, Ct))!;
        Assert.Equal([("770.01", entries[1].Id), ("770", entries[0].Id)], posted.Lines.Select(l => (l.CounterAccount!, l.ManualEntryId!.Value)));
        Assert.Equal(2, posted.Statements[0].Posted);

        // Aynı hareket ikinci kez işlenmez (eski sürüm).
        var again = await Service().PostAsync(w.Owner, w.Company, [Item(lines[0])], Ct);
        Assert.Equal(0, again.Done);

        // İşlenmiş hareketi olan ekstre silinmez.
        await Assert.ThrowsAsync<DomainException>(() => Service().DeleteStatementAsync(w.Owner, w.Company, posted.Statements[0].Id, Ct));

        // Fiş silinince hareket yeniden bekler; önceki işleme öneri olur.
        await Journal().DeleteAsync(w.Owner, rent.Entry.Id, rent.Version, Ct);
        var back = await PendingAsync(w);
        Assert.Equal(["GELEN EFT ALFA TICARET", "KİRA ÖDEMESİ"], back.Select(l => l.Description));
        Assert.Equal((SuggestionKind.None, (string?)null), (back[1].Suggestion.Kind, back[1].Suggestion.Account));

        // Kilitli döneme fiş girmez.
        await Journal().SetLockAsync(w.Owner, w.Company, new DateOnly(2026, 11, 30), Ct);
        var lockedLine = (await PendingAsync(w))[1];
        Assert.True(lockedLine.Locked);
        var locked = await Service().PostAsync(w.Owner, w.Company, [Item(lockedLine, "770")], Ct);
        Assert.Equal(0, locked.Done);
        Assert.Contains("dönem kilitli", Assert.Single(locked.Problems), StringComparison.Ordinal);
    }

    [Fact]
    public async Task OncekiIslemeSonrakiEkstredeOnerilir()
    {
        var w = await SeedAsync();
        await Service().ImportAsync(w.Owner, w.Company, "102.01", "a.csv", Csv("01.11.2026;AİDAT ÖDEMESİ SİTE 11;-750,00;"), Ct);
        await Service().PostAsync(w.Owner, w.Company, [Item((await PendingAsync(w))[0], "770")], Ct);
        await Service().ImportAsync(w.Owner, w.Company, "102.01", "b.csv", Csv("01.12.2026;AİDAT ÖDEMESİ SİTE 12;-750,00;"), Ct);
        var s = Assert.Single(await PendingAsync(w)).Suggestion;
        Assert.Equal((SuggestionKind.Learned, "770", true), (s.Kind, s.Account, s.Sure));
    }

    [Fact]
    public async Task BelgeEslesmesiVeresiyeOdenirBankadanOdenmisYoksayilir()
    {
        var w = await SeedAsync();
        await using (var db = postgres.CreateContext())
        {
            Document Doc(Direction direction, Payment payment, string party, decimal total, DateOnly date)
            {
                var d = Document.Create(w.Company, w.Member, DocSource.Manual,
                    new DocumentData(direction, DocType.EInvoice, party, "1234567890", null, "A1", null, null, date,
                        [new VatLine(20, total / 1.2m, total - (total / 1.2m))], total, payment, Category.Other), Now);
                d.Submit();
                return d;
            }
            db.Documents.AddRange(
                Doc(Direction.Sale, Payment.Credit, "Alfa Ticaret", 12000m, new DateOnly(2026, 10, 25)),
                Doc(Direction.Purchase, Payment.Bank, "Ev Sahibi", 15000m, new DateOnly(2026, 11, 4)));
            await db.SaveChangesAsync(Ct);
        }
        await Service().ImportAsync(w.Owner, w.Company, "102.01", "kasim.csv", November, Ct);
        var lines = await PendingAsync(w);
        Assert.Equal((SuggestionKind.Document, "120", true), (lines[1].Suggestion.Kind, lines[1].Suggestion.Account, lines[1].Suggestion.Sure));
        Assert.Equal(SuggestionKind.AlreadyPosted, lines[2].Suggestion.Kind);

        Assert.Equal(1, (await Service().PostAsync(w.Owner, w.Company, [Item(lines[1])], Ct)).Done);
        Assert.Equal(1, (await Service().IgnoreAsync(w.Owner, w.Company, [Item(lines[2])], Ct)).Done);
        await using (var db = postgres.CreateContext())
        {
            var linked = await db.BankLines.Where(l => l.CompanyId == w.Company && l.DocumentId != null).CountAsync(Ct);
            Assert.Equal(2, linked);
        }

        // Yoksayılan geri alınır; bağlı belge serbest kalır, yine "zaten kayıtlı" önerilir.
        var ignored = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Ignored, Ct))!.Lines;
        Assert.Equal(1, (await Service().RestoreAsync(w.Owner, w.Company, [Item(ignored[0])], Ct)).Done);
        var pending = await PendingAsync(w);
        Assert.Equal(SuggestionKind.AlreadyPosted, pending.Single(l => l.Description == "KİRA ÖDEMESİ").Suggestion.Kind);
    }

    [Fact]
    public async Task EkstreSilinirFirmaEkstresiVarkenSilinmez()
    {
        var w = await SeedAsync(withMember: false);
        await Service().ImportAsync(w.Owner, w.Company, "102.01", "kasim.csv", November, Ct);
        var view = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Pending, Ct))!;

        var companies = new CompanyService(postgres.CreateContext(), _clock);
        var company = (await companies.GetAsync(w.Owner, w.Company, Ct))!;
        var ex = await Assert.ThrowsAsync<DomainException>(() => companies.DeleteAsync(w.Owner, w.Company, company.Version, Ct));
        Assert.Contains("banka ekstresi", ex.Message, StringComparison.Ordinal);

        var other = await SeedAsync();
        await Assert.ThrowsAsync<CompanyNotFoundException>(() => Service().DeleteStatementAsync(other.Owner, other.Company, view.Statements[0].Id, Ct));
        await Service().DeleteStatementAsync(w.Staff, w.Company, view.Statements[0].Id, Ct);
        var after = (await Service().OverviewAsync(w.Owner, w.Company, BankLineStatus.Pending, Ct))!;
        Assert.Equal((0, 0), (after.Statements.Count, after.Count));
        // Silinen ekstre yeniden yüklenebilir.
        Assert.Equal(3, (await Service().ImportAsync(w.Owner, w.Company, "102.01", "kasim.csv", November, Ct)).Added);
    }
}
