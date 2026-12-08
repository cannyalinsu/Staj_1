using System.Net;
using System.Net.Http.Json;
using Mizan.Api.Endpoints;
using Mizan.Domain.Companies;
using Mizan.Infrastructure.Companies;
using static Mizan.Api.Tests.ApiFixture;

namespace Mizan.Api.Tests;

// Mobilden firma ekleme/düzenleme ve çalışan koduyla büroya katılma.
public class CompanyApiTests(ApiFixture api)
{
    private static CompanyRequest Request(string name, string? taxId = null) =>
        new(name, taxId ?? NewVkn(), BookType.Business, HasCar: true, "Kadıköy", "Kadıköy VD");

    [Fact]
    public async Task BuroSahibiFirmaEklerVeDuzenler()
    {
        var (email, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);

        var created = await PostAsync<CompanyCreated>(owner, "/api/firmalar", Request("Mavi Kırtasiye"));
        var c = Assert.Single((await GetAsync<MeResponse>(owner, "/api/ben")).Companies, x => x.Id == created.Id);
        Assert.Equal(("Mavi Kırtasiye", BookType.Business, true, CompanyRole.OfficeOwner), (c.Name, c.BookType, c.HasCar, c.Role));

        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{created.Id}", Request("Mavi Kırtasiye Ltd", c.TaxId)));
        Assert.Equal("Mavi Kırtasiye Ltd", (await GetAsync<MeResponse>(owner, "/api/ben")).Companies.Single(x => x.Id == created.Id).Name);
    }

    [Fact]
    public async Task MukellefVeYabanciFirmaEkleyipDegistiremez()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        var (strangerEmail, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        using var stranger = await api.LoginClientAsync(strangerEmail);
        var (member, _) = await api.NewMemberAsync(owner, companyId);

        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Post, "/api/firmalar", Request("X")));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("X")));
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(stranger, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("X")));
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{Guid.NewGuid()}", Request("X")));
        member.Dispose();
    }

    [Fact]
    public async Task BaskaBuroyaFirmaEklenmezVeBuroVarligiSizmaz()
    {
        var (email, _) = await api.NewOfficeAsync();
        var (otherEmail, otherCompany) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        using var other = await api.LoginClientAsync(otherEmail);
        var otherOffice = (await GetAsync<MeResponse>(other, "/api/ben")).Companies.Single().OfficeName;
        Assert.NotNull(otherOffice);
        var foreignOfficeId = await api.OfficeIdAsync(otherEmail);

        using var foreign = await owner.PostAsJsonAsync("/api/firmalar", Request("X") with { OfficeId = foreignOfficeId }, Json, TestContext.Current.CancellationToken);
        using var missing = await owner.PostAsJsonAsync("/api/firmalar", Request("X") with { OfficeId = Guid.NewGuid() }, Json, TestContext.Current.CancellationToken);
        Assert.Equal((HttpStatusCode.BadRequest, HttpStatusCode.BadRequest), (foreign.StatusCode, missing.StatusCode));
        Assert.Equal(Detail(await missing.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)),
            Detail(await foreign.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)));
        Assert.Single((await GetAsync<MeResponse>(other, "/api/ben")).Companies, c => c.Id == otherCompany);

        // Düzenlemede gövdedeki büro yok sayılır: firma başka büroya taşınmaz.
        var mine = (await GetAsync<MeResponse>(owner, "/api/ben")).Companies.Single();
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{mine.Id}",
            Request("Yeni Ad", mine.TaxId) with { OfficeId = foreignOfficeId }));
        Assert.Equal(mine.OfficeName, (await GetAsync<MeResponse>(owner, "/api/ben")).Companies.Single().OfficeName);
        Assert.Single((await GetAsync<MeResponse>(other, "/api/ben")).Companies);
    }

    [Fact]
    public async Task CalisanFirmaEklemezAtanmadigiFirmayiGormezVknDegistiremez()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var unassigned = await api.NewStaffAsync(email);
        using var assigned = await api.NewStaffAsync(email, assignTo: companyId);

        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(unassigned, HttpMethod.Post, "/api/firmalar", Request("X")));
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(unassigned, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("X")));

        var c = (await GetAsync<MeResponse>(assigned, "/api/ben")).Companies.Single();
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(assigned, HttpMethod.Put, $"/api/firmalar/{companyId}", Request(c.Name, NewVkn())));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(assigned, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("Deniz Gıda AŞ", c.TaxId)));
    }

    private static string? Detail(string json) =>
        System.Text.Json.JsonElement.Parse(json).GetProperty("detail").GetString();

    [Fact]
    public async Task CalisanKoduylaKayitVeKatilma()
    {
        var (email, _) = await api.NewOfficeAsync();

        // Hesapsız: çalışan koduyla mobilden kayıt.
        using var anon = api.Client();
        Assert.Equal(HttpStatusCode.OK, await SendAsync(anon, HttpMethod.Post, "/api/hesap/kayit",
            new RegisterRequest("Elif Kaya", NewEmail(), Password, await api.StaffCodeAsync(email), AcceptPrivacy: true)));

        // Hesaplı: başka bürodaki kişi çalışan koduyla katılır; firma görmez (atanmadı).
        var (otherEmail, otherCompany) = await api.NewOfficeAsync();
        using var other = await api.LoginClientAsync(otherEmail);
        var joined = await PostAsync<JoinResponse>(other, "/api/davetler/katil", new JoinRequest(await api.StaffCodeAsync(email)));
        Assert.Equal(("office", "Yılmaz Müşavirlik"), (joined.Kind, joined.Name));
        Assert.Equal([otherCompany], (await GetAsync<MeResponse>(other, "/api/ben")).Companies.Select(c => c.Id));
    }
}
