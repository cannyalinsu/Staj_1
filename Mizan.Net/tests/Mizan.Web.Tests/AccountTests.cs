using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Persistence;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

public class AccountTests(WebAppFixture fx)
{
    private const string AuthCookie = "mizan.oturum";
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    /// <summary>Blazor Türkçe harfleri HTML varlığı olarak yazar (ı → &amp;#x131;); karşılaştırmadan önce çözülür.</summary>
    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    /// <summary>Yönlendirme hedefi; site dışına çıkıyorsa host farklı olur.</summary>
    private static string RedirectTarget(HttpResponseMessage r)
    {
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var target = new Uri(new Uri("https://localhost"), r.Headers.Location!);
        Assert.Equal("localhost", target.Host);
        return target.PathAndQuery;
    }

    private static bool SetsAuthCookie(HttpResponseMessage r) =>
        r.Headers.TryGetValues("Set-Cookie", out var cookies)
        && cookies.Any(c => c.StartsWith(AuthCookie + "=", StringComparison.Ordinal)
                            && !c.StartsWith(AuthCookie + "=;", StringComparison.Ordinal));

    [Fact]
    public async Task GirisYapmamisKisiAnaSayfadanGiriseGider()
    {
        using var client = Client(fx.App);
        using var r = await client.GetAsync(new Uri("/", UriKind.Relative), Ct);

        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Equal("/giris?ReturnUrl=%2F", r.Headers.Location!.PathAndQuery);
    }

    [Fact]
    public async Task KayitHesapVeBuroAcarSahibiKayitOlanOlur()
    {
        var email = NewEmail();
        using var client = Client(fx.App);

        using var r = await RegisterAsync(client, email);

        Assert.Equal("/", RedirectTarget(r));
        Assert.True(SetsAuthCookie(r));

        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var user = await db.Users.SingleAsync(u => u.Email == email, Ct);
        Assert.Equal("Ayşe Yılmaz", user.DisplayName);
        var office = await db.Offices.SingleAsync(o => o.Members.Any(m => m.UserId == user.Id), Ct);
        Assert.Equal("Yılmaz Mali Müşavirlik", office.Name);
        Assert.Equal(OfficeRole.Owner, office.RoleOf(user.Id));

        // Oturum çerezi ana sayfayı açar.
        using var home = await client.GetAsync(new Uri("/", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, home.StatusCode);
        Assert.Contains("Ayşe Yılmaz", await TextAsync(home), StringComparison.Ordinal);
    }

    [Fact]
    public async Task AyniEpostaIleIkinciKayitAcilmazBuroDaAcilmaz()
    {
        var email = NewEmail();
        using (var first = await RegisterAsync(Client(fx.App), email))
            Assert.Equal(HttpStatusCode.Redirect, first.StatusCode);

        using var r = await RegisterAsync(Client(fx.App), email);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("Bu e-posta ile kayıtlı bir hesap var.", await TextAsync(r), StringComparison.Ordinal);
        Assert.False(SetsAuthCookie(r));

        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var user = await db.Users.SingleAsync(u => u.Email == email, Ct);
        Assert.Equal(1, await db.Offices.CountAsync(o => o.Members.Any(m => m.UserId == user.Id), Ct));
    }

    [Fact]
    public async Task KisaSifreyleKayitAcilmazHicbirSeyYazilmaz()
    {
        var email = NewEmail();
        using var r = await RegisterAsync(Client(fx.App), email, password: "kisa123");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("Şifre en az 10 karakter olmalı.", await TextAsync(r), StringComparison.Ordinal);

        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        Assert.False(await db.Users.AnyAsync(u => u.Email == email, Ct));
    }

    [Fact]
    public async Task DogruSifreyleGirisYapilirDonusAdresineGidilir()
    {
        var email = NewEmail();
        using (await RegisterAsync(Client(fx.App), email)) { }

        using var client = Client(fx.App);
        using var r = await LoginAsync(client, email, "uzun-bir-sifre-1", "/giris?ReturnUrl=%2Ffirmalar");

        Assert.Equal("/firmalar", RedirectTarget(r));
        Assert.True(SetsAuthCookie(r));
    }

    [Fact]
    public async Task YanlisSifreVeOlmayanHesapAyniIletiyiVerir()
    {
        var email = NewEmail();
        using (await RegisterAsync(Client(fx.App), email)) { }

        using var wrong = await LoginAsync(Client(fx.App), email, "yanlis-sifre-99");
        using var missing = await LoginAsync(Client(fx.App), NewEmail(), "yanlis-sifre-99");

        foreach (var r in new[] { wrong, missing })
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.False(SetsAuthCookie(r));
            Assert.Contains("Giriş yapılamadı.", await TextAsync(r), StringComparison.Ordinal);
        }
    }

    [Fact]
    public async Task BesHataliDenemedenSonraDogruSifreDeKabulEdilmez()
    {
        var email = NewEmail();
        using (await RegisterAsync(Client(fx.App), email)) { }

        for (var i = 0; i < 5; i++)
        {
            using var bad = await LoginAsync(Client(fx.App), email, "yanlis-sifre-99");
        }
        using var r = await LoginAsync(Client(fx.App), email, "uzun-bir-sifre-1");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.False(SetsAuthCookie(r));
    }

    [Theory]
    [InlineData("//kotu.example")]
    [InlineData("/\\kotu.example")]
    [InlineData("https://kotu.example/")]
    public async Task GiristenSonraBaskaSiteyeYonlendirilmez(string returnUrl)
    {
        var email = NewEmail();
        using (await RegisterAsync(Client(fx.App), email)) { }

        using var r = await LoginAsync(Client(fx.App), email, "uzun-bir-sifre-1",
            "/giris?ReturnUrl=" + Uri.EscapeDataString(returnUrl));

        Assert.Equal("/", RedirectTarget(r));
    }

    [Fact]
    public async Task CikisJetonsuzReddedilirJetonlaOturumKapanir()
    {
        var email = NewEmail();
        using var client = Client(fx.App);
        using (await RegisterAsync(client, email)) { }

        // Başka siteden gelen sahte form: antiforgery jetonu yok.
        using (var forged = await client.PostAsync(new Uri("/cikis", UriKind.Relative), new FormUrlEncodedContent([]), Ct))
            Assert.Equal(HttpStatusCode.BadRequest, forged.StatusCode);
        using (var stillIn = await client.GetAsync(new Uri("/", UriKind.Relative), Ct))
            Assert.Equal(HttpStatusCode.OK, stillIn.StatusCode);

        // Ana sayfadaki gerçek çıkış formu (jetonlu).
        using var r = await SubmitFormAsync(client, "/", [], postUrl: "/cikis");
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        using var after = await client.GetAsync(new Uri("/", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.Redirect, after.StatusCode);
    }

    [Theory]
    [InlineData("/giris")]
    [InlineData("/giris/")]   // aynı sayfa, sonda eğik çizgiyle: sınırı atlatamamalı
    [InlineData("/GIRIS")]
    public async Task GirisDenemeleriIpBasinaSinirlanir(string path)
    {
        await using var app = fx.CreateApp(formPostsPerMinute: 2);
        using var client = Client(app);

        for (var i = 0; i < 2; i++)
        {
            using var ok = await LoginAsync(client, NewEmail(), "yanlis-sifre-99", path);
            Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
        }
        using var r = await LoginAsync(client, NewEmail(), "yanlis-sifre-99", path);

        Assert.Equal(HttpStatusCode.TooManyRequests, r.StatusCode);
    }

    [Fact]
    public async Task KayitDenemeleriDeSinirlanir()
    {
        await using var app = fx.CreateApp(formPostsPerMinute: 1);
        using var client = Client(app);

        using (var first = await SubmitFormAsync(client, "/kayit/", [new("Input.Email", "x")]))
            Assert.Equal(HttpStatusCode.OK, first.StatusCode);
        using var r = await SubmitFormAsync(client, "/kayit/", [new("Input.Email", "x")]);

        Assert.Equal(HttpStatusCode.TooManyRequests, r.StatusCode);
    }

    [Fact]
    public async Task SayfaAcmakSinirlanmaz()
    {
        await using var app = fx.CreateApp(formPostsPerMinute: 1);
        using var client = Client(app);

        for (var i = 0; i < 5; i++)
        {
            using var r = await client.GetAsync(new Uri("/giris", UriKind.Relative), Ct);
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        }
    }

    [Fact]
    public async Task CikistanSonraEskiOturumCereziIseYaramaz()
    {
        var email = NewEmail();
        using var client = Client(fx.App);
        using var reg = await RegisterAsync(client, email);
        var stolen = reg.Headers.GetValues("Set-Cookie")
            .Single(c => c.StartsWith(AuthCookie + "=", StringComparison.Ordinal))
            .Split(';')[0];

        using (var r = await SubmitFormAsync(client, "/", [], postUrl: "/cikis"))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        // Çalınmış/kopyalanmış çerez başka bir istemciden denenir.
        using var other = Client(fx.App);
        using var req = new HttpRequestMessage(HttpMethod.Get, new Uri("/", UriKind.Relative));
        req.Headers.Add("Cookie", stolen);
        using var after = await other.SendAsync(req, Ct);
        Assert.Equal("/giris?ReturnUrl=%2F", RedirectTarget(after));
    }

    [Fact]
    public async Task AyniEpostaylaEszamanliKayitHataSayfasiVermez()
    {
        var email = NewEmail();
        var responses = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => RegisterAsync(Client(fx.App), email)));
        try
        {
            Assert.All(responses, r => Assert.True(
                r.StatusCode is HttpStatusCode.Redirect or HttpStatusCode.OK, $"durum {r.StatusCode}"));
            Assert.Single(responses, r => r.StatusCode == HttpStatusCode.Redirect);

            await using var scope = fx.App.Services.CreateAsyncScope();
            var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
            var user = await db.Users.SingleAsync(u => u.Email == email, Ct);
            Assert.Equal(1, await db.Offices.CountAsync(o => o.Members.Any(m => m.UserId == user.Id), Ct));
        }
        finally
        {
            foreach (var r in responses) r.Dispose();
        }
    }

    [Fact]
    public async Task AntiforgeryCereziYalnizHttpsIleGider()
    {
        using var r = await Client(fx.App).GetAsync(new Uri("/giris", UriKind.Relative), Ct);
        var cookie = r.Headers.GetValues("Set-Cookie").Single(c => c.StartsWith(".AspNetCore.Antiforgery", StringComparison.Ordinal));
        Assert.Contains("secure", cookie, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public async Task SifreUnutulunceKodlaYenilenirEskiOturumDuser()
    {
        var email = NewEmail();
        using var old = Client(fx.App);
        using (var r = await RegisterAsync(old, email)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        using var client = Client(fx.App);
        using (var r = await SubmitFormAsync(client, "/sifre-unuttum", [new("Input.Email", email)]))
            Assert.Equal($"/sifre-yenile?eposta={Uri.EscapeDataString(email)}", RedirectTarget(r));
        var code = await fx.MailCodeAsync(email);

        using (var r = await SubmitFormAsync(client, "/sifre-yenile",
                   [new("Input.Email", email), new("Input.Code", "000000" == code ? "111111" : "000000"),
                    new("Input.Password", "yepyeni-bir-sifre"), new("Input.ConfirmPassword", "yepyeni-bir-sifre")]))
            Assert.Contains("Kod hatalı", await TextAsync(r), StringComparison.Ordinal);

        using (var r = await SubmitFormAsync(client, "/sifre-yenile",
                   [new("Input.Email", email), new("Input.Code", code),
                    new("Input.Password", "yepyeni-bir-sifre"), new("Input.ConfirmPassword", "yepyeni-bir-sifre")]))
            Assert.Equal("/giris?yenilendi=1", RedirectTarget(r));

        using (var r = await LoginAsync(client, email, "uzun-bir-sifre-1")) Assert.False(SetsAuthCookie(r));
        using (var r = await LoginAsync(client, email, "yepyeni-bir-sifre")) Assert.True(SetsAuthCookie(r));
        using (var r = await old.GetAsync(new Uri("/", UriKind.Relative), Ct))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);   // eski çerez güvenlik damgasıyla düşer
    }
}
