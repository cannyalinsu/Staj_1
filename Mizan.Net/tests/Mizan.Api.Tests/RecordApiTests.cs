using Microsoft.Extensions.DependencyInjection;
using Microsoft.EntityFrameworkCore;
using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Mizan.Api.Endpoints;
using static Mizan.Api.Tests.ApiFixture;

namespace Mizan.Api.Tests;

// Demirbaş, personel ve cari kayıtları sunucuda: mükellef yazar, müşavir okur; başka büro göremez.
public class RecordApiTests(ApiFixture api)
{
    private async Task<(HttpClient Owner, HttpClient Member, Guid CompanyId)> SeedAsync()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        var owner = await api.LoginClientAsync(email);
        var (member, _) = await api.NewMemberAsync(owner, companyId);
        return (owner, member, companyId);
    }

    private static JsonElement Json(string text) => JsonElement.Parse(text);

    [Fact]
    public async Task KayitYazilirOkunurSilinir()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var id = Guid.NewGuid();
            var url = $"/api/firmalar/{companyId}/kayitlar/personel/{id}";
            Assert.Equal(HttpStatusCode.NoContent, await SendAsync(member, HttpMethod.Put, url,
                new RecordRequest(Json("""{"name":"Ali Veli","tckn":"10000000146","gross":30000.5}"""))));

            var list = await GetAsync<RecordDto[]>(owner, $"/api/firmalar/{companyId}/kayitlar/personel");
            var record = Assert.Single(list);
            Assert.Equal(id, record.Id);
            Assert.Equal("Ali Veli", record.Data.GetProperty("name").GetString());
            Assert.Equal(30000.5m, record.Data.GetProperty("gross").GetDecimal());
            Assert.Empty(await GetAsync<RecordDto[]>(owner, $"/api/firmalar/{companyId}/kayitlar/cari"));

            Assert.Equal(HttpStatusCode.NoContent, await SendAsync(owner, HttpMethod.Delete, url));
            Assert.Empty(await GetAsync<RecordDto[]>(member, $"/api/firmalar/{companyId}/kayitlar/personel"));
        }
    }

    [Fact]
    public async Task BaskaBuroBilinmeyenTurVeGecersizIcerik()
    {
        var (owner, member, companyId) = await SeedAsync();
        var (otherOwner, otherMember, otherCompany) = await SeedAsync();
        using (owner)
        using (member)
        using (otherOwner)
        using (otherMember)
        {
            var id = Guid.NewGuid();
            var url = $"/api/firmalar/{companyId}/kayitlar/demirbas/{id}";
            Assert.Equal(HttpStatusCode.NoContent, await SendAsync(member, HttpMethod.Put, url, new RecordRequest(Json("""{"name":"Forklift"}"""))));

            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Get, $"/api/firmalar/{companyId}/kayitlar/demirbas"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Put, url, new RecordRequest(Json("{}"))));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Delete, url));
            // Kendi firması adına başkasının kayıt kimliği: 404, kayıt taşınmaz.
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Put,
                $"/api/firmalar/{otherCompany}/kayitlar/demirbas/{id}", new RecordRequest(Json("{}"))));

            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(member, HttpMethod.Get, $"/api/firmalar/{companyId}/kayitlar/Personel"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(member, HttpMethod.Get, $"/api/firmalar/{companyId}/kayitlar/belgeler"));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Put, url, new RecordRequest(Json("[1]"))));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Put, url, new { }));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Put, url,
                new RecordRequest(Json($$"""{"a":"{{new string('x', 20_000)}}"}"""))));

            var record = Assert.Single(await GetAsync<RecordDto[]>(owner, $"/api/firmalar/{companyId}/kayitlar/demirbas"));
            Assert.Equal("Forklift", record.Data.GetProperty("name").GetString());
        }
    }

    [Fact]
    public async Task KayitYazmaKullaniciBasinaSinirli()
    {
        await using var limited = api.CreateApp(accountPerMinute: 10_000)
            .WithWebHostBuilder(b => b.UseSetting("Kayit:DakikadaYazma", "2"));
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = api.Authed((await LoginAsync(api.Client(limited), email)).AccessToken);
        using var client = limited.CreateClient(new() { BaseAddress = new Uri("https://localhost"), AllowAutoRedirect = false });
        client.DefaultRequestHeaders.Authorization = owner.DefaultRequestHeaders.Authorization;

        var statuses = new List<HttpStatusCode>();
        for (var i = 0; i < 3; i++)
            statuses.Add(await SendAsync(client, HttpMethod.Put, $"/api/firmalar/{companyId}/kayitlar/cari/{Guid.NewGuid()}", new RecordRequest(Json("{}"))));
        Assert.Equal([HttpStatusCode.NoContent, HttpStatusCode.NoContent, HttpStatusCode.TooManyRequests], statuses);
        Assert.Equal(HttpStatusCode.OK, await SendAsync(client, HttpMethod.Get, $"/api/firmalar/{companyId}/kayitlar/cari"));   // okuma sınırsız
    }

    [Fact]
    public async Task KilitliDonemiDegistirenKayit409()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var url = $"/api/firmalar/{companyId}/kayitlar/cari/{Guid.NewGuid()}";
            var date = new DateTimeOffset(2026, 11, 10, 0, 0, 0, TimeSpan.FromHours(3)).ToUnixTimeMilliseconds();
            var move = $$"""{"kind":"collection","method":"bank","partyName":"Çınar","date":{{date}},"amount":500}""";
            Assert.Equal(HttpStatusCode.NoContent, await SendAsync(member, HttpMethod.Put, url, new RecordRequest(Json(move))));

            using (var scope = api.App.Services.CreateScope())
            {
                var db = scope.ServiceProvider.GetRequiredService<Mizan.Infrastructure.Persistence.MizanDbContext>();
                var company = await db.Companies.SingleAsync(c => c.Id == companyId, TestContext.Current.CancellationToken);
                company.LockThrough(new DateOnly(2026, 11, 30));
                await db.SaveChangesAsync(TestContext.Current.CancellationToken);
            }

            Assert.Equal(HttpStatusCode.Conflict, await SendAsync(member, HttpMethod.Put, url, new RecordRequest(Json(move.Replace("500", "600", StringComparison.Ordinal)))));
            Assert.Equal(HttpStatusCode.Conflict, await SendAsync(member, HttpMethod.Delete, url));
        }
    }
}
