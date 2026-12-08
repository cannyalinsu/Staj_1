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
    private static CompanyRequest Request(string name, string? taxId = null, uint? version = null) =>
        new(name, taxId ?? NewVkn(), BookType.Business, HasCar: true, "Kadıköy", "Kadıköy VD", Version: version);

    private static async Task<CompanyDto> CompanyAsync(HttpClient client, Guid companyId) =>
        (await GetAsync<MeResponse>(client, "/api/ben")).Companies.Single(c => c.Id == companyId);

    [Fact]
    public async Task BuroSahibiFirmaEklerVeDuzenler()
    {
        var (email, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);

        var created = await PostAsync<CompanyCreated>(owner, "/api/firmalar", Request("Mavi Kırtasiye"));
        var c = Assert.Single((await GetAsync<MeResponse>(owner, "/api/ben")).Companies, x => x.Id == created.Id);
        Assert.Equal(("Mavi Kırtasiye", BookType.Business, true, CompanyRole.OfficeOwner), (c.Name, c.BookType, c.HasCar, c.Role));

        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{created.Id}", Request("Mavi Kırtasiye Ltd", c.TaxId, c.Version)));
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
        var version = (await CompanyAsync(member, companyId)).Version;
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("X", version: version)));
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(stranger, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("X", version: version)));
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{Guid.NewGuid()}", Request("X", version: version)));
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
            Request("Yeni Ad", mine.TaxId, mine.Version) with { OfficeId = foreignOfficeId }));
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
        var c = (await GetAsync<MeResponse>(assigned, "/api/ben")).Companies.Single();
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(unassigned, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("X", version: c.Version)));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(assigned, HttpMethod.Put, $"/api/firmalar/{companyId}", Request(c.Name, NewVkn(), c.Version)));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(assigned, HttpMethod.Put, $"/api/firmalar/{companyId}", Request("Deniz Gıda AŞ", c.TaxId, c.Version)));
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

    [Fact]
    public async Task EskiSurumleDuzenlemeBaskasininDegisikligininUstuneYazmaz()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        var c = await CompanyAsync(owner, companyId);
        var url = $"/api/firmalar/{companyId}";

        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Put, url, Request("Sürümsüz", c.TaxId)));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, url, Request("Birinci", c.TaxId, c.Version)));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Put, url, Request("Eski form", c.TaxId, c.Version)));
        Assert.Equal("Birinci", (await CompanyAsync(owner, companyId)).Name);
    }

    [Fact]
    public async Task BosFirmaSilinirBelgeliYaDaKayitliFirmaSilinmez()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);

        // Boş firma: eski sürümle silinmez, güncel sürümle silinir; sonra yok.
        var empty = (await PostAsync<CompanyCreated>(owner, "/api/firmalar", Request("Yanlış Firma"))).Id;
        var version = (await CompanyAsync(owner, empty)).Version;
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{empty}",
            Request("Yanlış Firma 2", (await CompanyAsync(owner, empty)).TaxId, version)));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Delete, $"/api/firmalar/{empty}?surum={version}"));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Delete,
            $"/api/firmalar/{empty}?surum={(await CompanyAsync(owner, empty)).Version}"));
        Assert.DoesNotContain((await GetAsync<MeResponse>(owner, "/api/ben")).Companies, c => c.Id == empty);
        Assert.Equal(HttpStatusCode.NotFound, await SendAsync(owner, HttpMethod.Delete, $"/api/firmalar/{empty}?surum={version}"));

        // Yan kaydı olan firma silinmez.
        var withRecord = (await PostAsync<CompanyCreated>(owner, "/api/firmalar", Request("Kayıtlı Firma"))).Id;
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"/api/firmalar/{withRecord}/kayitlar/cari/{Guid.NewGuid()}",
            new RecordRequest(System.Text.Json.JsonElement.Parse("""{"name":"Tedarikçi"}"""))));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Delete,
            $"/api/firmalar/{withRecord}?surum={(await CompanyAsync(owner, withRecord)).Version}"));

        // Belgesi olan firma silinmez.
        var (member, _) = await api.NewMemberAsync(owner, companyId);
        using (member)
        {
            await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(new DocumentFields(
                Mizan.Domain.Documents.Direction.Purchase, Mizan.Domain.Documents.DocType.Receipt, "Lokanta", "1234567890", null, "0042", null, null,
                new DateOnly(2026, 12, 3), [new VatLineDto(10, 1090.91m, 109.09m)], 1200m, Mizan.Domain.Documents.Payment.Card,
                Mizan.Domain.Documents.Category.Food, null), Mizan.Domain.Documents.DocSource.Manual, Submit: false));
        }
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Delete,
            $"/api/firmalar/{companyId}?surum={(await CompanyAsync(owner, companyId)).Version}"));
        Assert.Contains((await GetAsync<MeResponse>(owner, "/api/ben")).Companies, c => c.Id == companyId);
    }

    [Fact]
    public async Task FirmayiYalnizBuroSahibiSiler()
    {
        var (email, _) = await api.NewOfficeAsync();
        var (strangerEmail, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        using var stranger = await api.LoginClientAsync(strangerEmail);
        var companyId = (await PostAsync<CompanyCreated>(owner, "/api/firmalar", Request("Boş Firma"))).Id;
        using var staff = await api.NewStaffAsync(email, assignTo: companyId);
        var (member, _) = await api.NewMemberAsync(owner, companyId);
        using (member)
        {
            var url = $"/api/firmalar/{companyId}?surum={(await CompanyAsync(owner, companyId)).Version}";
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(staff, HttpMethod.Delete, url));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Delete, url));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(stranger, HttpMethod.Delete, url));
            Assert.Contains((await GetAsync<MeResponse>(owner, "/api/ben")).Companies, c => c.Id == companyId);

            // Mükellefi bağlı firma sahibine de silinmez (telefonda gönderilmemiş fişi olabilir).
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Delete,
                $"/api/firmalar/{companyId}?surum={(await CompanyAsync(owner, companyId)).Version}"));
            Assert.Single((await GetAsync<MeResponse>(member, "/api/ben")).Companies);
        }

        // Yalnız çalışanı atanmış firma silinir; çalışan da artık görmez.
        var assignedOnly = (await PostAsync<CompanyCreated>(owner, "/api/firmalar", Request("Atamalı Firma"))).Id;
        using var staff2 = await api.NewStaffAsync(email, assignTo: assignedOnly);
        Assert.Single((await GetAsync<MeResponse>(staff2, "/api/ben")).Companies);
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Delete,
            $"/api/firmalar/{assignedOnly}?surum={(await CompanyAsync(owner, assignedOnly)).Version}"));
        Assert.Empty((await GetAsync<MeResponse>(staff2, "/api/ben")).Companies);
    }

    [Fact]
    public async Task BuroEkibiMobildenYonetilir()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        var office = Assert.Single(await GetAsync<OfficeDto[]>(owner, "/api/burolar"));
        Assert.Equal((0, 0), (office.Staff.Count, office.ActiveInvites));

        // Sahip telefondan çalışan kodu üretir, çalışan bu kodla kayıt olur.
        var invite = await PostAsync<InviteResponse>(owner, $"/api/burolar/{office.Id}/davet", new { });
        Assert.Equal(1, Assert.Single(await GetAsync<OfficeDto[]>(owner, "/api/burolar")).ActiveInvites);
        var staffEmail = NewEmail();
        using (var anon = api.Client())
            Assert.Equal(HttpStatusCode.OK, await SendAsync(anon, HttpMethod.Post, "/api/hesap/kayit",
                new RegisterRequest("Elif Kaya", staffEmail, Password, invite.Code, AcceptPrivacy: true)));
        using var staff = await api.LoginClientAsync(staffEmail);
        var staffId = (await GetAsync<MeResponse>(staff, "/api/ben")).Id;
        Assert.Equal(staffId, Assert.Single(Assert.Single(await GetAsync<OfficeDto[]>(owner, "/api/burolar")).Staff).Id);

        // Atama: önce görmez, atanınca görür, kaldırılınca yine görmez.
        var url = $"/api/firmalar/{companyId}/calisanlar";
        Assert.False(Assert.Single(await GetAsync<CompanyStaffDto[]>(owner, url)).Assigned);
        Assert.Empty((await GetAsync<MeResponse>(staff, "/api/ben")).Companies);
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"{url}/{staffId}", new AssignRequest(true)));
        Assert.True(Assert.Single(await GetAsync<CompanyStaffDto[]>(owner, url)).Assigned);
        Assert.Equal([companyId], (await GetAsync<MeResponse>(staff, "/api/ben")).Companies.Select(c => c.Id));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"{url}/{staffId}", new AssignRequest(false)));
        Assert.Empty((await GetAsync<MeResponse>(staff, "/api/ben")).Companies);

        // Bürodan çıkarma: atamalar da gider, listede kalmaz.
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Put, $"{url}/{staffId}", new AssignRequest(true)));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Delete, $"/api/burolar/{office.Id}/calisanlar/{staffId}"));
        Assert.Empty(Assert.Single(await GetAsync<OfficeDto[]>(owner, "/api/burolar")).Staff);
        Assert.Empty((await GetAsync<MeResponse>(staff, "/api/ben")).Companies);
    }

    [Fact]
    public async Task BuroEkibiniYalnizSahipYonetir()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        var (strangerEmail, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        using var stranger = await api.LoginClientAsync(strangerEmail);
        using var staff = await api.NewStaffAsync(email, assignTo: companyId);
        var (member, _) = await api.NewMemberAsync(owner, companyId);
        using (member)
        {
            var officeId = await api.OfficeIdAsync(email);
            var staffId = (await GetAsync<MeResponse>(staff, "/api/ben")).Id;

            foreach (var other in new[] { stranger, staff, member })
            {
                // Sahibi olmadığı büro listede yok; işlemler 404 (büro/firma varlığı sızmaz).
                Assert.DoesNotContain(await GetAsync<OfficeDto[]>(other, "/api/burolar"), o => o.Id == officeId);
                Assert.Equal(HttpStatusCode.NotFound, await SendAsync(other, HttpMethod.Post, $"/api/burolar/{officeId}/davet", new { }));
                Assert.Equal(HttpStatusCode.NotFound, await SendAsync(other, HttpMethod.Get, $"/api/firmalar/{companyId}/calisanlar"));
                Assert.Equal(HttpStatusCode.NotFound, await SendAsync(other, HttpMethod.Put,
                    $"/api/firmalar/{companyId}/calisanlar/{staffId}", new AssignRequest(false)));
                Assert.Equal(HttpStatusCode.NotFound, await SendAsync(other, HttpMethod.Delete, $"/api/burolar/{officeId}/calisanlar/{staffId}"));
            }
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(owner, HttpMethod.Post, $"/api/burolar/{Guid.NewGuid()}/davet", new { }));
            Assert.Equal(0, Assert.Single(await GetAsync<OfficeDto[]>(owner, "/api/burolar")).ActiveInvites);
            Assert.Single((await GetAsync<MeResponse>(staff, "/api/ben")).Companies);
        }
    }
}
