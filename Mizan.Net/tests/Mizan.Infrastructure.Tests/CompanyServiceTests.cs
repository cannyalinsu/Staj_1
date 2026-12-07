using Microsoft.Extensions.Time.Testing;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Firma kullanım senaryoları: kim ekler, kim görür, kim değiştirir. Gerçek PostgreSQL.
public class CompanyServiceTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private CompanyService Service() => new(postgres.CreateContext(), new FakeTimeProvider(Now));

    private async Task<uint> VersionAsync(Guid userId, Guid companyId) =>
        (await Service().GetAsync(userId, companyId, Ct))?.Version ?? 0;

    private static CompanyInput Input(string name, string taxId) =>
        new(name, taxId, BookType.Balance, HasCar: false, Address: null, TaxOffice: null);

    private sealed record World(Guid Owner, Guid Staff, Guid Client, Guid Stranger, Guid OfficeId, Guid Assigned, Guid ClientCompany);

    /// <summary>Büro: sahip, çalışan (yalnız "Atanan"a atanmış), "Mükellefli" firmanın mükellefi; ayrıca büro dışı biri.</summary>
    private async Task<World> SeedAsync()
    {
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var staff = await NewUserAsync(db);
        var client = await NewUserAsync(db);
        var stranger = await NewUserAsync(db);

        var office = Office.Create("Büro", owner, Now);
        office.AddStaff(staff);
        var assigned = Company.Create(office.Id, "Atanan", NewVkn(), BookType.Balance, Now);
        var withClient = Company.Create(office.Id, "Mükellefli", NewVkn(), BookType.Business, Now);
        assigned.AssignStaff(office, staff);
        withClient.AddMember(client);
        db.Offices.Add(office);
        db.Companies.AddRange(assigned, withClient);
        await db.SaveChangesAsync(Ct);
        return new World(owner, staff, client, stranger, office.Id, assigned.Id, withClient.Id);
    }

    [Fact]
    public async Task SahipFirmaEklerVeRoluBuroSahibiOlur()
    {
        var w = await SeedAsync();
        var id = await Service().CreateAsync(w.Owner, w.OfficeId,
            new CompanyInput("  Yeni Ltd  ", NewVkn(), BookType.Freelance, true, "Kadıköy", "Kadıköy VD"), Ct);

        var detail = await Service().GetAsync(w.Owner, id, Ct);
        Assert.NotNull(detail);
        Assert.Equal("Yeni Ltd", detail.Name);
        Assert.Equal(BookType.Freelance, detail.BookType);
        Assert.True(detail.HasCar);
        Assert.Equal("Kadıköy VD", detail.TaxOffice);
        Assert.Equal(CompanyRole.OfficeOwner, detail.Role);
        Assert.True(detail.CanEdit);
    }

    [Fact]
    public async Task CalisanVeYabanciFirmaEkleyemez()
    {
        var w = await SeedAsync();
        foreach (var user in new[] { w.Staff, w.Stranger, w.Client })
        {
            var ex = await Assert.ThrowsAsync<DomainException>(() =>
                Service().CreateAsync(user, w.OfficeId, Input("X", NewVkn()), Ct));
            Assert.Equal("Bu büroya firma ekleme yetkiniz yok.", ex.Message);
        }
    }

    [Fact]
    public async Task AyniVergiNumarasiBurodaIkinciKezEklenemez()
    {
        var w = await SeedAsync();
        var vkn = NewVkn();
        await Service().CreateAsync(w.Owner, w.OfficeId, Input("Bir", vkn), Ct);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().CreateAsync(w.Owner, w.OfficeId, Input("İki", vkn), Ct));
        Assert.Equal("Bu vergi numarasıyla büroda zaten bir firma var.", ex.Message);
    }

    [Fact]
    public async Task GecersizVergiNumarasiReddedilir()
    {
        var w = await SeedAsync();
        var valid = NewVkn();
        var wrongCheckDigit = valid[..9] + (char)('0' + (valid[9] - '0' + 1) % 10);
        foreach (var taxId in new[] { "12345", wrongCheckDigit, "1111111111" })
        {
            await Assert.ThrowsAsync<DomainException>(() =>
                Service().CreateAsync(w.Owner, w.OfficeId, Input("X", taxId), Ct));
        }
    }

    [Fact]
    public async Task ListedeRolHerKisiyeGoreDogru()
    {
        var w = await SeedAsync();

        var owner = await Service().ListAsync(w.Owner, null, Ct);
        Assert.Equal([("Atanan", CompanyRole.OfficeOwner), ("Mükellefli", CompanyRole.OfficeOwner)],
            owner.Select(r => (r.Name, r.Role)));

        var staff = await Service().ListAsync(w.Staff, null, Ct);
        Assert.Equal([("Atanan", CompanyRole.AssignedStaff)], staff.Select(r => (r.Name, r.Role)));

        var client = await Service().ListAsync(w.Client, null, Ct);
        Assert.Equal([("Mükellefli", CompanyRole.Member)], client.Select(r => (r.Name, r.Role)));

        Assert.Empty(await Service().ListAsync(w.Stranger, null, Ct));
    }

    [Theory]
    [InlineData("ışık")]
    [InlineData("IŞIK")]
    [InlineData("Işık")]
    public async Task AramaTurkceBuyukKucukHarfDuyarsiz(string term)
    {
        var w = await SeedAsync();
        await Service().CreateAsync(w.Owner, w.OfficeId, Input("IŞIK Gıda", NewVkn()), Ct);
        await Service().CreateAsync(w.Owner, w.OfficeId, Input("İnci Yapı", NewVkn()), Ct);

        var found = await Service().ListAsync(w.Owner, term, Ct);

        Assert.Equal(["IŞIK Gıda"], found.Select(r => r.Name));
    }

    [Fact]
    public async Task AramaVergiNumarasindaDaCalisir()
    {
        var w = await SeedAsync();
        var vkn = NewVkn();
        await Service().CreateAsync(w.Owner, w.OfficeId, Input("Numaralı", vkn), Ct);

        var found = await Service().ListAsync(w.Owner, vkn[..6], Ct);

        Assert.Contains(found, r => r.Name == "Numaralı");
    }

    [Fact]
    public async Task GorulemeyenFirmaYokSayilir()
    {
        var w = await SeedAsync();
        Assert.Null(await Service().GetAsync(w.Stranger, w.Assigned, Ct));
        Assert.Null(await Service().GetAsync(w.Staff, w.ClientCompany, Ct));    // atanmamış
        Assert.Null(await Service().GetAsync(w.Client, w.Assigned, Ct));        // başka firmanın mükellefi
        Assert.Null(await Service().GetAsync(w.Owner, Guid.CreateVersion7(), Ct));

        await Assert.ThrowsAsync<CompanyNotFoundException>(() =>
            Service().UpdateAsync(w.Stranger, w.Assigned, Input("Ele geçirildi", NewVkn()), 0, Ct));
    }

    [Fact]
    public async Task AtanmisCalisanDuzenlerMukellefDuzenleyemez()
    {
        var w = await SeedAsync();
        var before = await Service().GetAsync(w.Staff, w.Assigned, Ct);
        await Service().UpdateAsync(w.Staff, w.Assigned,
            new CompanyInput("Atanan A.Ş.", before!.TaxId, BookType.Business, true, "Adres", "Vergi dairesi"), before.Version, Ct);

        var detail = await Service().GetAsync(w.Owner, w.Assigned, Ct);
        Assert.Equal("Atanan A.Ş.", detail!.Name);
        Assert.Equal(BookType.Business, detail.BookType);

        var client = await Service().GetAsync(w.Client, w.ClientCompany, Ct);
        Assert.False(client!.CanEdit);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().UpdateAsync(w.Client, w.ClientCompany, Input("Değişti", NewVkn()), client.Version, Ct));
        Assert.Equal("Firma bilgilerini yalnız müşavir bürosu değiştirebilir.", ex.Message);
    }

    [Fact]
    public async Task DuzenlemedeBaskaFirmaninVergiNumarasiAlinamaz()
    {
        var w = await SeedAsync();
        var other = await Service().GetAsync(w.Owner, w.ClientCompany, Ct);

        var version = await VersionAsync(w.Owner, w.Assigned);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().UpdateAsync(w.Owner, w.Assigned, Input("Atanan", other!.TaxId), version, Ct));
        Assert.Equal("Bu vergi numarasıyla büroda zaten bir firma var.", ex.Message);
    }

    [Fact]
    public async Task DuzenlemeKendiVergiNumarasiniKorurken()
    {
        var w = await SeedAsync();
        var current = await Service().GetAsync(w.Owner, w.Assigned, Ct);

        await Service().UpdateAsync(w.Owner, w.Assigned, Input("Yalnız ad değişti", current!.TaxId), current.Version, Ct);

        Assert.Equal("Yalnız ad değişti", (await Service().GetAsync(w.Owner, w.Assigned, Ct))!.Name);
    }

    [Fact]
    public async Task CalisanVergiNumarasiniDegistiremezBaskaFirmayiYoklayamaz()
    {
        var w = await SeedAsync();
        var current = await Service().GetAsync(w.Staff, w.Assigned, Ct);
        var hidden = await Service().GetAsync(w.Owner, w.ClientCompany, Ct);   // çalışana atanmamış firma

        foreach (var taxId in new[] { hidden!.TaxId, NewVkn() })
        {
            var ex = await Assert.ThrowsAsync<DomainException>(() =>
                Service().UpdateAsync(w.Staff, w.Assigned, Input("Atanan", taxId), current!.Version, Ct));
            Assert.Equal("Vergi numarasını yalnız büro sahibi değiştirebilir.", ex.Message);
        }
    }

    [Fact]
    public async Task EskiFormlaKaydetmekArayaGirenDegisikligiSilmez()
    {
        var w = await SeedAsync();
        var opened = await Service().GetAsync(w.Owner, w.Assigned, Ct);   // iki kişi aynı formu açtı

        await Service().UpdateAsync(w.Staff, w.Assigned, Input("Çalışanın değişikliği", opened!.TaxId), opened.Version, Ct);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            Service().UpdateAsync(w.Owner, w.Assigned, Input("Sahibin değişikliği", opened.TaxId), opened.Version, Ct));

        Assert.StartsWith("Firma bu arada başka biri tarafından değiştirildi.", ex.Message, StringComparison.Ordinal);
        Assert.Equal("Çalışanın değişikliği", (await Service().GetAsync(w.Owner, w.Assigned, Ct))!.Name);
    }

    [Fact]
    public async Task TanimsizDefterTuruKaydedilmez()
    {
        var w = await SeedAsync();
        var ex = await Assert.ThrowsAsync<DomainException>(() => Service().CreateAsync(w.Owner, w.OfficeId,
            new CompanyInput("X", NewVkn(), (BookType)99, false, null, null), Ct));
        Assert.Equal("Defter türü geçersiz.", ex.Message);
    }
}
