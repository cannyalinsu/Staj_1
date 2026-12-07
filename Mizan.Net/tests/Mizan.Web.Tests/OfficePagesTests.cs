using System.Net;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Infrastructure.Persistence;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Davetle kayıt, kodla katılma, büro çalışanı daveti ve firma ataması uçtan uca.
public partial class OfficePagesTests(WebAppFixture fx)
{
    private const string Password = "uzun-bir-sifre-1";
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static Task<HttpResponseMessage> GetAsync(HttpClient client, string url) =>
        client.GetAsync(new Uri(url, UriKind.Relative), Ct);

    private static async Task<string> CreateCompanyAsync(HttpClient client, string name)
    {
        using var r = await SubmitFormAsync(client, "/firmalar/yeni",
        [
            new("Input.Name", name),
            new("Input.TaxId", NewVkn()),
            new("Input.BookType", "Business"),
        ]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return new Uri(new Uri("https://localhost"), r.Headers.Location!).AbsolutePath;
    }

    private static async Task<string> CompanyCodeAsync(HttpClient owner, string companyUrl)
    {
        using var r = await SubmitFormAsync(owner, companyUrl, [new("_handler", "davet")]);
        return CompanyCode().Match(await TextAsync(r)).Groups["code"].Value;
    }

    private static Task<HttpResponseMessage> InviteRegisterAsync(HttpClient client, string email, string code) =>
        SubmitFormAsync(client, "/kayit/davetle",
        [
            new("Input.InviteCode", code),
            new("Input.DisplayName", "Deniz Kaya"),
            new("Input.Email", email),
            new("Input.Password", Password),
            new("Input.ConfirmPassword", Password),
            new("Input.AcceptPrivacy", "true"),
        ]);

    private async Task<Guid> UserIdAsync(string email)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Users
            .Where(u => u.Email == email).Select(u => u.Id).SingleAsync(Ct);
    }

    private async Task<bool> IsAssignedAsync(string companyUrl, Guid userId)
    {
        var id = Guid.Parse(companyUrl.Split('/')[2], System.Globalization.CultureInfo.InvariantCulture);
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Companies
            .AnyAsync(c => c.Id == id && c.Assignments.Any(a => a.UserId == userId), Ct);
    }

    [Fact]
    public async Task DavetleKayitOlanMukellefFirmayaBaglanir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyUrl = await CreateCompanyAsync(owner, "Davetli Ltd");
        var code = await CompanyCodeAsync(owner, companyUrl);

        using var member = Client(fx.App);
        var email = NewEmail();
        using (var r = await InviteRegisterAsync(member, email, code)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        // Mükellef masası açılır, firması var; müşavir ekranları kapalı.
        using var home = await GetAsync(member, "/");
        var html = await TextAsync(home);
        Assert.DoesNotContain("Henüz bir firmaya bağlı değilsiniz", html, StringComparison.Ordinal);
        Assert.Contains("Davet kodu gir", html, StringComparison.Ordinal);
        using var companies = await GetAsync(member, "/firmalar");
        Assert.NotEqual(HttpStatusCode.OK, companies.StatusCode);
    }

    [Fact]
    public async Task GecersizKodlaHesapAcilmaz()
    {
        using var client = Client(fx.App);
        var email = NewEmail();

        using var r = await InviteRegisterAsync(client, email, "ABCDEFGHJK");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains(Mizan.Domain.Companies.CompanyInvite.InvalidMessage, await TextAsync(r), StringComparison.Ordinal);
        await using var scope = fx.App.Services.CreateAsyncScope();
        Assert.False(await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Users.AnyAsync(u => u.Email == email, Ct));
    }

    [Fact]
    public async Task HesabiOlanKodlaIkinciFirmayaKatilir()
    {
        using var owner = await fx.NewOwnerAsync();
        var first = await CreateCompanyAsync(owner, "Birinci Ltd");
        var second = await CreateCompanyAsync(owner, "İkinci Ltd");
        using var member = Client(fx.App);
        var email = NewEmail();
        using (var r = await InviteRegisterAsync(member, email, await CompanyCodeAsync(owner, first))) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var code = await CompanyCodeAsync(owner, second);

        using var joined = await SubmitFormAsync(member, "/katil", [new("Input.Code", code)]);

        var html = await TextAsync(joined);
        Assert.Contains("data-test=\"katildi\"", html, StringComparison.Ordinal);
        Assert.Contains("İkinci Ltd", html, StringComparison.Ordinal);
        await using var scope = fx.App.Services.CreateAsyncScope();
        var memberId = await UserIdAsync(email);
        Assert.Equal(2, await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Companies
            .CountAsync(c => c.Members.Any(m => m.UserId == memberId), Ct));

        // Aynı kod ikinci kez kullanılamaz.
        using var again = await SubmitFormAsync(member, "/katil", [new("Input.Code", code)]);
        Assert.Contains(Mizan.Domain.Companies.CompanyInvite.InvalidMessage, await TextAsync(again), StringComparison.Ordinal);
    }

    [Fact]
    public async Task CalisanDavetEdilirAtanirVeCikarilir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyUrl = await CreateCompanyAsync(owner, "Atamalı Ltd");

        using var office = await GetAsync(owner, "/buro");
        var officeId = OfficeButton().Match(await TextAsync(office)).Groups["id"].Value;
        using var created = await SubmitFormAsync(owner, "/buro", [new("_handler", "calisan-davet"), new("InviteOffice", officeId)]);
        var code = StaffCode().Match(await TextAsync(created)).Groups["code"].Value;
        Assert.Matches("^[A-Z0-9]{10}$", code);

        using var staff = Client(fx.App);
        var email = NewEmail();
        using (var r = await InviteRegisterAsync(staff, email, code)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var staffId = await UserIdAsync(email);

        // Çalışan müşavir ekranlarını görür ama atanmamış firmayı göremez, büro ekibini yönetemez.
        using (var r = await GetAsync(staff, "/firmalar")) Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        using (var r = await GetAsync(staff, companyUrl)) Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(staff, "/buro")) Assert.Contains("Büro ekibini büro sahibi yönetir", await TextAsync(r), StringComparison.Ordinal);

        using (var r = await SubmitFormAsync(owner, companyUrl, [new("_handler", "atama"), new("Assign", $"{staffId}:1")]))
            Assert.Contains("Firma çalışana atandı.", await TextAsync(r), StringComparison.Ordinal);
        Assert.True(await IsAssignedAsync(companyUrl, staffId));
        using (var r = await GetAsync(staff, companyUrl)) Assert.Equal(HttpStatusCode.OK, r.StatusCode);

        using (var r = await SubmitFormAsync(owner, "/buro", [new("_handler", "cikar"), new("Remove", $"{officeId}:{staffId}")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.False(await IsAssignedAsync(companyUrl, staffId));
        // Artık müşavir değil: müşavir sayfaları girişe/erişim reddine yönlendirir.
        using (var r = await GetAsync(staff, companyUrl)) Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);
        using (var r = await GetAsync(staff, "/firmalar")) Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);
    }

    [Fact]
    public async Task BaskaBuroCalisanAtayamazCikaramaz()
    {
        using var victim = await fx.NewOwnerAsync();
        var companyUrl = await CreateCompanyAsync(victim, "Kurban Ltd");
        using var victimOffice = await GetAsync(victim, "/buro");
        var officeId = OfficeButton().Match(await TextAsync(victimOffice)).Groups["id"].Value;
        using var created = await SubmitFormAsync(victim, "/buro", [new("_handler", "calisan-davet"), new("InviteOffice", officeId)]);
        var code = StaffCode().Match(await TextAsync(created)).Groups["code"].Value;
        using var staff = Client(fx.App);
        var email = NewEmail();
        using (var r = await InviteRegisterAsync(staff, email, code)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var staffId = await UserIdAsync(email);

        using var attacker = await fx.NewOwnerAsync();
        var ownUrl = await CreateCompanyAsync(attacker, "Saldırgan Ltd");

        // Kendi sayfasındaki form jetonuyla kurbanın firmasına atama: firma görülemez, form çizilmez.
        using (var r = await SubmitFormAsync(attacker, ownUrl, [new("_handler", "atama"), new("Assign", $"{staffId}:1")], postUrl: companyUrl))
            Assert.Contains(r.StatusCode, new[] { HttpStatusCode.BadRequest, HttpStatusCode.NotFound });
        Assert.False(await IsAssignedAsync(companyUrl, staffId));

        // Kendi büro sayfasından kurbanın çalışanını çıkarma.
        using (var r = await SubmitFormAsync(attacker, "/buro", [new("_handler", "cikar"), new("Remove", $"{officeId}:{staffId}")]))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await SubmitFormAsync(attacker, "/buro", [new("_handler", "calisan-davet"), new("InviteOffice", officeId)]))
        {
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
            Assert.DoesNotMatch(StaffCode(), await TextAsync(r));
        }
        using (var r = await GetAsync(staff, "/buro")) Assert.Contains("Büro ekibini büro sahibi yönetir", await TextAsync(r), StringComparison.Ordinal);
        await using var scope = fx.App.Services.CreateAsyncScope();
        Assert.True(await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Offices
            .AnyAsync(o => o.Members.Any(m => m.UserId == staffId), Ct));
    }

    [GeneratedRegex("""data-test="davet-kodu">(?<code>[A-Z0-9]{10})<""")]
    private static partial Regex CompanyCode();

    [GeneratedRegex("""data-test="calisan-kodu">(?<code>[A-Z0-9]{10})<""")]
    private static partial Regex StaffCode();

    [GeneratedRegex("""name="InviteOffice" value="(?<id>[0-9a-f-]{36})" """)]
    private static partial Regex OfficeButton();
}
