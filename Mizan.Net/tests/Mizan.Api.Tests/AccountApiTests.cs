using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Api.Endpoints;
using Mizan.Domain.Companies;
using Mizan.Infrastructure.Companies;
using static Mizan.Api.Tests.ApiFixture;

namespace Mizan.Api.Tests;

// Mobil hesap akışı: giriş, yenileme, çıkış (jetonu düşürür), davetle kayıt, hız sınırı.
public class AccountApiTests(ApiFixture api)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task GirisJetonVerirBenUcuFirmalariRoluyleDondurur()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        var token = await LoginAsync(api.Client(), email);
        Assert.Equal("Bearer", token.TokenType);
        Assert.Equal(30 * 60, token.ExpiresIn);

        using var client = api.Authed(token.AccessToken);
        var me = await GetAsync<MeResponse>(client, "/api/ben");
        Assert.Equal("Ayşe Yılmaz", me.DisplayName);
        var company = Assert.Single(me.Companies);
        Assert.Equal((companyId, CompanyRole.OfficeOwner), (company.Id, company.Role));
        Assert.Equal((false, "", "", "Yılmaz Müşavirlik"), (company.HasCar, company.Address, company.TaxOffice, company.OfficeName));

        // Enum'lar Flutter'daki adlarla metin olarak gider.
        var raw = await client.GetStringAsync(new Uri("/api/ben", UriKind.Relative), Ct);
        Assert.Contains("\"role\":\"officeOwner\"", raw, StringComparison.Ordinal);
        Assert.Contains("\"bookType\":\"balance\"", raw, StringComparison.Ordinal);
    }

    [Fact]
    public async Task YanlisSifreVeOlmayanEpostaAyniYaniti()
    {
        var (email, _) = await api.NewOfficeAsync();
        using var client = api.Client();
        using var wrong = await client.PostAsJsonAsync("/api/hesap/giris", new LoginRequest(email, "yanlis-sifre-123"), Json, Ct);
        using var none = await client.PostAsJsonAsync("/api/hesap/giris", new LoginRequest(NewEmail(), "yanlis-sifre-123"), Json, Ct);

        Assert.Equal(HttpStatusCode.Unauthorized, wrong.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, none.StatusCode);
        Assert.Equal(
            (await wrong.Content.ReadFromJsonAsync<ProblemDetails>(Ct))!.Detail,
            (await none.Content.ReadFromJsonAsync<ProblemDetails>(Ct))!.Detail);
    }

    [Fact]
    public async Task JetonsuzIstek401SahteJeton401()
    {
        using var anon = api.Client();
        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(anon, HttpMethod.Get, "/api/ben"));
        using var fake = api.Authed("uydurma-jeton");
        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(fake, HttpMethod.Get, "/api/ben"));
    }

    [Fact]
    public async Task YenilemeYeniJetonVerir()
    {
        var (email, _) = await api.NewOfficeAsync();
        var first = await LoginAsync(api.Client(), email);

        var next = await PostAsync<AccessTokenResponse>(api.Client(), "/api/hesap/yenile", new RefreshRequest(first.RefreshToken));

        using var client = api.Authed(next.AccessToken);
        Assert.Equal(HttpStatusCode.OK, await SendAsync(client, HttpMethod.Get, "/api/ben"));
        Assert.Equal(HttpStatusCode.Unauthorized,
            await SendAsync(api.Client(), HttpMethod.Post, "/api/hesap/yenile", new RefreshRequest(first.AccessToken)));  // erişim jetonu yenileme jetonu değildir
        var third = await PostAsync<AccessTokenResponse>(api.Client(), "/api/hesap/yenile", new RefreshRequest(next.RefreshToken));
        Assert.NotEqual(next.RefreshToken, third.RefreshToken);
    }

    [Fact]
    public async Task KullanilmisYenilemeJetonuOturumuKapatir()
    {
        var (email, _) = await api.NewOfficeAsync();
        var stolen = await LoginAsync(api.Client(), email);
        var other = await LoginAsync(api.Client(), email);              // başka cihaz, ayrı oturum
        var thief = await PostAsync<AccessTokenResponse>(api.Client(), "/api/hesap/yenile", new RefreshRequest(stolen.RefreshToken));
        thief = await PostAsync<AccessTokenResponse>(api.Client(), "/api/hesap/yenile", new RefreshRequest(thief.RefreshToken));

        // Asıl sahip iki dönüş eski jetonu kullanınca (kayıp yanıt payının dışında) tekrar fark edilir:
        // oturum kapanır, hırsızın yeni jetonu da yenilenemez.
        Assert.Equal(HttpStatusCode.Unauthorized,
            await SendAsync(api.Client(), HttpMethod.Post, "/api/hesap/yenile", new RefreshRequest(stolen.RefreshToken)));
        Assert.Equal(HttpStatusCode.Unauthorized,
            await SendAsync(api.Client(), HttpMethod.Post, "/api/hesap/yenile", new RefreshRequest(thief.RefreshToken)));
        // Diğer cihazın oturumu etkilenmez.
        Assert.Equal(HttpStatusCode.OK,
            await SendAsync(api.Client(), HttpMethod.Post, "/api/hesap/yenile", new RefreshRequest(other.RefreshToken)));
    }

    [Fact]
    public async Task KodlaKatilmaKullaniciBasinaSinirli()
    {
        await using var app = api.CreateApp(accountPerMinute: 10_000, joinsPerHour: 2);
        var (email, _) = await api.NewOfficeAsync();
        var (otherEmail, _) = await api.NewOfficeAsync();
        async Task<HttpClient> Login(string mail)
        {
            var client = api.Client(app);
            client.DefaultRequestHeaders.Authorization = new("Bearer", (await LoginAsync(api.Client(app), mail)).AccessToken);
            return client;
        }
        using var guesser = await Login(email);
        using var neighbour = await Login(otherEmail);

        var codes = new List<HttpStatusCode>();
        for (var i = 0; i < 3; i++)
            codes.Add(await SendAsync(guesser, HttpMethod.Post, "/api/davetler/katil", new JoinRequest("ABCDEFGHJK")));

        Assert.Equal([HttpStatusCode.BadRequest, HttpStatusCode.BadRequest, HttpStatusCode.TooManyRequests], codes);
        // Aynı IP'deki başka kullanıcı etkilenmez.
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(neighbour, HttpMethod.Post, "/api/davetler/katil", new JoinRequest("ABCDEFGHJK")));
    }

    [Theory]
    [InlineData("203.0.113.7", "203.0.113.7")]
    [InlineData("::ffff:203.0.113.7", "203.0.113.7")]
    [InlineData("2001:db8:1:2:aaaa:bbbb:cccc:dddd", "2001:db8:1:2::/64")]
    [InlineData("2001:db8:1:2::1", "2001:db8:1:2::/64")]
    public void HizSiniriAnahtariIpv6daAgOnEki(string address, string key) =>
        Assert.Equal(key, ClientKeys.ForAddress(IPAddress.Parse(address)));

    [Fact]
    public async Task CikisTumJetonlariHemenDusurur()
    {
        var (email, _) = await api.NewOfficeAsync();
        var phone = await LoginAsync(api.Client(), email);
        var tablet = await LoginAsync(api.Client(), email);
        using var phoneClient = api.Authed(phone.AccessToken);
        using var tabletClient = api.Authed(tablet.AccessToken);
        Assert.Equal(HttpStatusCode.OK, await SendAsync(tabletClient, HttpMethod.Get, "/api/ben"));

        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(phoneClient, HttpMethod.Post, "/api/hesap/cikis"));

        // Süresi dolmamış erişim jetonu da yenileme jetonu da artık geçmez.
        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(phoneClient, HttpMethod.Get, "/api/ben"));
        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(tabletClient, HttpMethod.Get, "/api/ben"));
        Assert.Equal(HttpStatusCode.Unauthorized,
            await SendAsync(api.Client(), HttpMethod.Post, "/api/hesap/yenile", new RefreshRequest(tablet.RefreshToken)));
    }

    [Fact]
    public async Task DavetKoduylaKayitOlanMukellefFirmayiGorur()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);

        var (member, memberEmail) = await api.NewMemberAsync(owner, companyId);
        using (member)
        {
            var me = await GetAsync<MeResponse>(member, "/api/ben");
            Assert.Equal((memberEmail, "Mehmet Demir"), (me.Email, me.DisplayName));
            var company = Assert.Single(me.Companies);
            Assert.Equal((companyId, CompanyRole.Member), (company.Id, company.Role));

            // Mükellef davet üretemez; firma ona "yok" görünür.
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(member, HttpMethod.Post, $"/api/firmalar/{companyId}/davet", new { }));
        }
    }

    [Fact]
    public async Task GecersizKodlaKayitHesapAcmaz()
    {
        var email = NewEmail();
        using var client = api.Client();
        using var r = await client.PostAsJsonAsync("/api/hesap/kayit",
            new RegisterRequest("Mehmet Demir", email, Password, "ABCD2345", AcceptPrivacy: true), Json, Ct);

        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Contains(CompanyInvite.InvalidMessage, await r.Content.ReadAsStringAsync(Ct), StringComparison.Ordinal);
        using var login = await client.PostAsJsonAsync("/api/hesap/giris", new LoginRequest(email, Password), Json, Ct);
        Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
    }

    [Fact]
    public async Task KodBirKezKullanilirAydinlatmaOnaysizKayitYok()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        var invite = await PostAsync<InviteResponse>(owner, $"/api/firmalar/{companyId}/davet", new { });
        using var client = api.Client();

        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(client, HttpMethod.Post, "/api/hesap/kayit",
            new RegisterRequest("A B", NewEmail(), Password, invite.Code, AcceptPrivacy: false)));
        Assert.Equal(HttpStatusCode.OK, await SendAsync(client, HttpMethod.Post, "/api/hesap/kayit",
            new RegisterRequest("A B", NewEmail(), Password, invite.Code.ToLowerInvariant(), AcceptPrivacy: true)));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(client, HttpMethod.Post, "/api/hesap/kayit",
            new RegisterRequest("A B", NewEmail(), Password, invite.Code, AcceptPrivacy: true)));
    }

    [Fact]
    public async Task VarOlanKullaniciKodlaKatilir()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        var (otherEmail, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        using var other = await api.LoginClientAsync(otherEmail);
        var invite = await PostAsync<InviteResponse>(owner, $"/api/firmalar/{companyId}/davet", new { });

        var joined = await PostAsync<JoinResponse>(other, "/api/davetler/katil", new JoinRequest(invite.Code));

        Assert.Equal(companyId, joined.CompanyId);
        Assert.Contains((await GetAsync<MeResponse>(other, "/api/ben")).Companies, c => c.Id == companyId && c.Role == CompanyRole.Member);
    }

    [Fact]
    public async Task HesapUclariHizSinirli()
    {
        await using var app = api.CreateApp(accountPerMinute: 2);
        using var client = api.Client(app);
        var codes = new List<HttpStatusCode>();
        for (var i = 0; i < 3; i++)
            codes.Add(await SendAsync(client, HttpMethod.Post, "/api/hesap/giris", new LoginRequest(NewEmail(), "yanlis-sifre-123")));

        Assert.Equal([HttpStatusCode.Unauthorized, HttpStatusCode.Unauthorized, HttpStatusCode.TooManyRequests], codes);
    }

    [Fact]
    public async Task YenilemeYanitiKaybolursaEskiJetonBirKezDahaGecer()
    {
        var (email, _) = await api.NewOfficeAsync();
        var first = await LoginAsync(api.Client(), email);
        await PostAsync<AccessTokenResponse>(api.Client(), "/api/hesap/yenile", new RefreshRequest(first.RefreshToken));   // yanıt "kayboldu"

        var retry = await PostAsync<AccessTokenResponse>(api.Client(), "/api/hesap/yenile", new RefreshRequest(first.RefreshToken));
        using var client = api.Authed(retry.AccessToken);
        Assert.Equal(HttpStatusCode.OK, await SendAsync(client, HttpMethod.Get, "/api/ben"));
    }

    [Fact]
    public async Task MukellefHesabiniSilerBelgesiFirmadaKalir()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        var (member, memberEmail) = await api.NewMemberAsync(owner, companyId);
        using (member)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(
                new DocumentFields(Mizan.Domain.Documents.Direction.Purchase, Mizan.Domain.Documents.DocType.Receipt, "Lokanta", null, null, null, null, null,
                    null, null, 100m, Mizan.Domain.Documents.Payment.Cash, Mizan.Domain.Documents.Category.Food, null),
                Mizan.Domain.Documents.DocSource.Manual, Submit: true));

            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Post, "/api/hesap/sil", new DeleteAccountRequest("yanlis-sifre-123")));
            Assert.Equal(HttpStatusCode.NoContent, await SendAsync(member, HttpMethod.Post, "/api/hesap/sil", new DeleteAccountRequest(Password)));

            Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(member, HttpMethod.Get, "/api/ben"));
            using var login = await api.Client().PostAsJsonAsync("/api/hesap/giris", new LoginRequest(memberEmail, Password), Json, Ct);
            Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
            Assert.Equal(HttpStatusCode.OK, await SendAsync(owner, HttpMethod.Get, $"/api/belgeler/{doc.Id}"));   // VUK: belge firmada
        }
    }

    [Fact]
    public async Task BuronunTekSahibiHesabiniSilemez()
    {
        var (email, _) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);

        using var r = await owner.PostAsJsonAsync("/api/hesap/sil", new DeleteAccountRequest(Password), Json, Ct);

        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Contains("devret", await r.Content.ReadAsStringAsync(Ct), StringComparison.Ordinal);
        Assert.Equal(HttpStatusCode.OK, await SendAsync(owner, HttpMethod.Get, "/api/ben"));
    }

    private static async Task<(HttpStatusCode Status, string Body)> ResetAsync(HttpClient client, string email, string code, string password)
    {
        using var r = await client.PostAsJsonAsync("/api/hesap/sifre-yenile", new ResetPasswordRequest(email, code, password), Json, Ct);
        return (r.StatusCode, await r.Content.ReadAsStringAsync(Ct));
    }

    [Fact]
    public async Task SifreKodlaYenilenirOturumlarKapanirKodBirKezKullanilir()
    {
        var (email, _) = await api.NewOfficeAsync();
        var before = await LoginAsync(api.Client(), email);
        var client = api.Client();

        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(client, HttpMethod.Post, "/api/hesap/sifre-unuttum", new ForgotPasswordRequest(NewEmail())));
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(client, HttpMethod.Post, "/api/hesap/sifre-unuttum", new ForgotPasswordRequest(" " + email.ToUpperInvariant() + " ")));
        var code = await api.MailCodeAsync(email);
        Assert.Matches("^[0-9]{6}$", code);

        var wrong = code == "000000" ? "111111" : "000000";
        var (status, body) = await ResetAsync(client, email, wrong, "yepyeni-bir-sifre");
        Assert.Equal(HttpStatusCode.BadRequest, status);
        Assert.Contains("Kod hatalı", body, StringComparison.Ordinal);
        Assert.Equal(HttpStatusCode.BadRequest, (await ResetAsync(client, email, code, "kisa")).Status);   // şifre kuralı

        Assert.Equal(HttpStatusCode.NoContent, (await ResetAsync(client, email, code, "yepyeni-bir-sifre")).Status);

        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(client, HttpMethod.Post, "/api/hesap/yenile", new RefreshRequest(before.RefreshToken)));
        using (var old = api.Authed(before.AccessToken))
            Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(old, HttpMethod.Get, "/api/ben"));
        await LoginAsync(client, email, "yepyeni-bir-sifre");
        Assert.Equal(HttpStatusCode.BadRequest, (await ResetAsync(client, email, code, "baska-bir-sifre-9")).Status);   // kod tek kullanımlık
    }

    [Fact]
    public async Task YanlisKodlarHesabiKilitlerOlmayanHesapAyniYanitiAlir()
    {
        var (email, _) = await api.NewOfficeAsync();
        var client = api.Client();
        Assert.Equal(HttpStatusCode.NoContent, await SendAsync(client, HttpMethod.Post, "/api/hesap/sifre-unuttum", new ForgotPasswordRequest(email)));
        var code = await api.MailCodeAsync(email);
        var wrong = code == "000000" ? "111111" : "000000";

        var (_, unknown) = await ResetAsync(client, NewEmail(), wrong, "yepyeni-bir-sifre");
        var (_, known) = await ResetAsync(client, email, wrong, "yepyeni-bir-sifre");
        static string Errors(string json) => System.Text.Json.JsonElement.Parse(json).GetProperty("errors").GetRawText();
        Assert.Equal(Errors(unknown), Errors(known));   // izleme kimliği dışında aynı

        for (var i = 0; i < 4; i++) await ResetAsync(client, email, wrong, "yepyeni-bir-sifre");
        Assert.Equal(HttpStatusCode.BadRequest, (await ResetAsync(client, email, code, "yepyeni-bir-sifre")).Status);   // kilitli: doğru kod da geçmez
        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(client, HttpMethod.Post, "/api/hesap/giris", new LoginRequest(email, Password)));
    }

    [Fact]
    public void UretimdeSmtpYoksaUygulamaAcilmaz()
    {
        using var production = api.CreateApp(accountPerMinute: 10)
            .WithWebHostBuilder(b => b.UseEnvironment("Production").UseSetting("Eposta:Klasor", ""));
        var e = Assert.ThrowsAny<Exception>(() => production.CreateClient());
        Assert.Contains("Eposta:Smtp:Host", e.ToString(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task UretimdeKlasorAcikcaVerilirseKodKlasoreYazilir()
    {
        // Kendi sunucusu (docker compose): SMTP yoksa yönetici kodu klasörden okur.
        using var production = api.CreateApp(accountPerMinute: 10)
            .WithWebHostBuilder(b => b.UseEnvironment("Production"));
        using var client = production.CreateClient(new() { BaseAddress = new Uri("https://localhost") });
        using var r = await client.GetAsync(new Uri("/health", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.IsType<Mizan.Infrastructure.Mail.FolderMailTransport>(production.Services.GetRequiredService<Mizan.Infrastructure.Mail.IMailTransport>());
    }
}
