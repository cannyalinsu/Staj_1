using System.Net;
using Microsoft.AspNetCore.Hosting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Onay kuyruğu ve belge ekranı uçtan uca: toplu onay formu, soru/ret, kiracı ayrımı, geliştirme örnekleri.
public class InboxPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static Task<HttpResponseMessage> GetAsync(HttpClient client, string url) =>
        client.GetAsync(new Uri(url, UriKind.Relative), Ct);

    private sealed record Owner(HttpClient Client, Guid UserId, Guid CompanyId) : IDisposable
    {
        public void Dispose() => Client.Dispose();
    }

    /// <summary>Kayıt olmuş büro sahibi ve bürosunda bir firma.</summary>
    private async Task<Owner> OwnerWithCompanyAsync()
    {
        var email = NewEmail();
        var client = Client(fx.App);
        using (var r = await RegisterAsync(client, email)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var userId = await db.Users.Where(u => u.Email == email).Select(u => u.Id).SingleAsync(Ct);
        var companies = scope.ServiceProvider.GetRequiredService<CompanyService>();
        var office = Assert.Single(await companies.OwnedOfficesAsync(userId, Ct));
        var companyId = await companies.CreateAsync(userId, office.Id,
            new CompanyInput("Kuyruk Ltd", NewVkn(), BookType.Balance, false, null, null), Ct);
        return new Owner(client, userId, companyId);
    }

    private async Task<Guid> SendAsync(Owner o, decimal total = 1100m, Category category = Category.Food, VatLine[]? lines = null)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        var data = new DocumentData(Direction.Purchase, DocType.Receipt, "Çınar Lokanta", NewVkn(), null,
            Guid.NewGuid().ToString("N")[..6], null, null, new DateOnly(2026, 12, 3),
            lines ?? [VatLine.FromGross(10, total)], total, Payment.Card, category);
        return await scope.ServiceProvider.GetRequiredService<DocumentService>()
            .CreateAsync(o.UserId, o.CompanyId, DocSource.Ocr, data, submit: true, Ct);
    }

    private async Task<DocStatus> StatusAsync(Guid id)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Documents
            .Where(d => d.Id == id).Select(d => d.Status).SingleAsync(Ct);
    }

    [Fact]
    public async Task SorunsuzBelgelerSeciliGelirTopluOnaylanir()
    {
        using var o = await OwnerWithCompanyAsync();
        var ready = await SendAsync(o);
        var warned = await SendAsync(o, total: 999m, lines: []);   // KDV ayrımı yok: uyarı

        string readyValue, warnedValue;
        using (var page = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/kuyruk"))
        {
            var html = await TextAsync(page);
            Assert.Matches($"value=\"{ready}:\\d+\"[^>]*checked", html);
            Assert.DoesNotMatch($"value=\"{warned}:\\d+\"[^>]*checked", html);
            Assert.Contains("KDV ayrımı yok", html, StringComparison.Ordinal);
            readyValue = System.Text.RegularExpressions.Regex.Match(html, $"value=\"({ready}:\\d+)\"").Groups[1].Value;
            warnedValue = System.Text.RegularExpressions.Regex.Match(html, $"value=\"({warned}:\\d+)\"").Groups[1].Value;
        }

        using var r = await SubmitFormAsync(o.Client, $"/firmalar/{o.CompanyId}/kuyruk",
            [new("Selected", readyValue), new("Selected", warnedValue)]);

        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.EndsWith($"/firmalar/{o.CompanyId}/kuyruk?onaylanan=2&atlanan=0", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        Assert.Equal(DocStatus.Approved, await StatusAsync(ready));
        Assert.Equal(DocStatus.Approved, await StatusAsync(warned));
    }

    [Fact]
    public async Task BelgeSayfasiDenetimVeYevmiyeyiGosterir()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await SendAsync(o, total: 1100m);

        using var r = await GetAsync(o.Client, $"/belgeler/{id}");
        var html = await TextAsync(r);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("Çınar Lokanta", html, StringComparison.Ordinal);
        Assert.Contains("Genel yönetim giderleri", html, StringComparison.Ordinal);   // 770
        Assert.Contains("İndirilecek KDV", html, StringComparison.Ordinal);           // 191
        Assert.Contains("₺1.100,00", html, StringComparison.Ordinal);
        Assert.Contains("Onayla", html, StringComparison.Ordinal);
    }

    [Fact]
    public async Task SoruSorulurKuyruktaNotuylaGorunur()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await SendAsync(o);

        using (var empty = await SubmitFormAsync(o.Client, $"/belgeler/{id}", [new("_handler", "soru"), new("AskNote", " ")]))
        {
            Assert.Equal(HttpStatusCode.OK, empty.StatusCode);
            Assert.Contains("Soru boş olamaz.", await TextAsync(empty), StringComparison.Ordinal);
        }

        using var r = await SubmitFormAsync(o.Client, $"/belgeler/{id}",
            [new("_handler", "soru"), new("AskNote", "Bu yemek kimlerle yendi?")]);

        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Equal(DocStatus.Question, await StatusAsync(id));
        using var inbox = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/kuyruk");
        Assert.Contains("Bu yemek kimlerle yendi?", await TextAsync(inbox), StringComparison.Ordinal);
    }

    [Fact]
    public async Task RetNedeniyleYapilir()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await SendAsync(o);

        using var r = await SubmitFormAsync(o.Client, $"/belgeler/{id}",
            [new("_handler", "ret"), new("RejectNote", "Fiş okunmuyor, yeniden çekin.")]);

        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Equal(DocStatus.Rejected, await StatusAsync(id));
    }

    [Fact]
    public async Task EskiSayfadanKararVerilemez()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await SendAsync(o);
        using var page = await GetAsync(o.Client, $"/belgeler/{id}");   // sürüm bu sayfada
        var stale = System.Text.RegularExpressions.Regex.Match(await page.Content.ReadAsStringAsync(Ct),
            "name=\"RejectVersion\" value=\"(\\d+)\"").Groups[1].Value;

        using (var ask = await SubmitFormAsync(o.Client, $"/belgeler/{id}", [new("_handler", "soru"), new("AskNote", "Fatura var mı?")]))
            Assert.Equal(HttpStatusCode.Redirect, ask.StatusCode);

        using var r = await SubmitFormAsync(o.Client, $"/belgeler/{id}",
            [new("_handler", "ret"), new("RejectNote", "Okunmuyor"), new("RejectVersion", stale)]);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("Belge bu arada başka biri tarafından değiştirildi.", await TextAsync(r), StringComparison.Ordinal);
        Assert.Equal(DocStatus.Question, await StatusAsync(id));
    }

    [Fact]
    public async Task BaskaBuroKuyruguVeBelgeyiGoremezOnaylayamaz()
    {
        using var victim = await OwnerWithCompanyAsync();
        var id = await SendAsync(victim);
        using var attacker = await OwnerWithCompanyAsync();
        var own = await SendAsync(attacker);   // saldırganın kuyruğunda da belge olsun: toplu onay formu sayfada var

        using (var r = await GetAsync(attacker.Client, $"/firmalar/{victim.CompanyId}/kuyruk"))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(attacker.Client, $"/belgeler/{id}"))
        {
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
            Assert.DoesNotContain("Çınar Lokanta", await TextAsync(r), StringComparison.Ordinal);
        }

        // Kendi kuyruğundaki jetonla kurbanın firmasına toplu onay.
        using (var r = await SubmitFormAsync(attacker.Client, $"/firmalar/{attacker.CompanyId}/kuyruk",
                   [new("Selected", $"{id}:0")], postUrl: $"/firmalar/{victim.CompanyId}/kuyruk"))
        {
            // Sayfa 404'e düşer, form çizilmez; Blazor gönderimi 400 ile reddeder. Olmayan firmada da aynısı.
            Assert.True(r.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.BadRequest, $"durum {r.StatusCode}");
        }
        using (var r = await SubmitFormAsync(attacker.Client, $"/firmalar/{attacker.CompanyId}/kuyruk",
                   [new("Selected", $"{id}:0")], postUrl: $"/firmalar/{Guid.CreateVersion7()}/kuyruk"))
            Assert.True(r.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.BadRequest, $"durum {r.StatusCode}");
        // Kendi firmasının kuyruğuna kurbanın belge kimliği: sessizce atlanır.
        using (var r = await SubmitFormAsync(attacker.Client, $"/firmalar/{attacker.CompanyId}/kuyruk", [new("Selected", $"{id}:0")]))
            Assert.Contains("onaylanan=0", r.Headers.Location!.OriginalString, StringComparison.Ordinal);

        Assert.Equal(DocStatus.Sent, await StatusAsync(id));
        Assert.Equal(DocStatus.Sent, await StatusAsync(own));
    }

    [Fact]
    public async Task BelgeGoruntusuYalnizGorenBurodaAcilir()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await SendAsync(o);
        await using (var scope = fx.App.Services.CreateAsyncScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
            var version = await db.Documents.Where(d => d.Id == id)
                .Select(d => EF.Property<uint>(d, "Version")).SingleAsync(Ct);
            await scope.ServiceProvider.GetRequiredService<DocumentService>()
                .SaveImageAsync(o.UserId, id, version, Mizan.Tests.Shared.TestJpeg.Make(), Ct);
        }

        using (var page = await GetAsync(o.Client, $"/belgeler/{id}"))
            Assert.Contains($"/belgeler/{id}/gorsel", await TextAsync(page), StringComparison.Ordinal);
        using (var r = await GetAsync(o.Client, $"/belgeler/{id}/gorsel"))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Equal("image/jpeg", r.Content.Headers.ContentType?.MediaType);
            Assert.Equal("nosniff", r.Headers.GetValues("X-Content-Type-Options").Single());
        }

        using var stranger = await OwnerWithCompanyAsync();
        using (var r = await GetAsync(stranger.Client, $"/belgeler/{id}/gorsel"))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using var anonymous = Client(fx.App);
        using (var r = await GetAsync(anonymous, $"/belgeler/{id}/gorsel"))
            Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);
    }

    [Fact]
    public async Task OrnekBelgelerYalnizGelistirmedeJetonlaVeKendiFirmasina()
    {
        using var o = await OwnerWithCompanyAsync();
        var path = $"/gelistirme/firmalar/{o.CompanyId}/ornek-belgeler";

        using (var forged = await o.Client.PostAsync(new Uri(path, UriKind.Relative), new FormUrlEncodedContent([]), Ct))
            Assert.Equal(HttpStatusCode.BadRequest, forged.StatusCode);

        using var stranger = await OwnerWithCompanyAsync();
        using (var r = await SubmitFormAsync(stranger.Client, $"/firmalar/{stranger.CompanyId}", [], postUrl: path))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);

        using (var r = await SubmitFormAsync(o.Client, $"/firmalar/{o.CompanyId}", [], postUrl: path))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        using var inbox = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/kuyruk");
        var html = await TextAsync(inbox);
        Assert.Contains("Mükerrer olabilir", html, StringComparison.Ordinal);
        Assert.Contains("₺12.000 üstü fatura olmalı", html, StringComparison.Ordinal);

        // Yayında uç nokta hiç eşlenmez (bilinmeyen POST 404 sayfasına yeniden yönlendiği için durum koduna bakılmaz).
        await using var production = new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program>()
            .WithWebHostBuilder(b => b.UseEnvironment("Production")
                .UseSetting("Eposta:Smtp:Host", "smtp.ornek.invalid").UseSetting("Eposta:Smtp:Gonderen", "noreply@ornek.invalid"));
        var routes = production.Services.GetRequiredService<Microsoft.AspNetCore.Routing.EndpointDataSource>().Endpoints
            .OfType<Microsoft.AspNetCore.Routing.RouteEndpoint>().Select(e => e.RoutePattern.RawText ?? "").ToList();
        Assert.Contains(routes, r => r.StartsWith("/giris", StringComparison.Ordinal));
        Assert.DoesNotContain(routes, r => r.StartsWith("/gelistirme", StringComparison.Ordinal));
    }
}
