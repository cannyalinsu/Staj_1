using System.Net;
using Microsoft.Extensions.DependencyInjection;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Firma ekranları uçtan uca: form gönderimi, yetki ve kiracı ayrımı (başkasının firması 404).
public class CompanyPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static Task<HttpResponseMessage> GetAsync(HttpClient client, string url) =>
        client.GetAsync(new Uri(url, UriKind.Relative), Ct);

    private static KeyValuePair<string, string>[] CompanyFields(string name, string taxId) =>
    [
        new("Input.Name", name),
        new("Input.TaxId", taxId),
        new("Input.BookType", "Business"),
        new("Input.HasCar", "true"),
        new("Input.TaxOffice", "Kadıköy"),
        new("Input.Address", "Moda Cad. 1"),
    ];

    /// <summary>Formla firma ekler, detay adresini döndürür.</summary>
    private static async Task<string> CreateCompanyAsync(HttpClient client, string name, string taxId)
    {
        using var r = await SubmitFormAsync(client, "/firmalar/yeni", CompanyFields(name, taxId));
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return new Uri(new Uri("https://localhost"), r.Headers.Location!).AbsolutePath;
    }

    [Theory]
    [InlineData("/firmalar")]
    [InlineData("/firmalar/yeni")]
    public async Task FirmaSayfalariGirisIster(string url)
    {
        using var r = await GetAsync(Client(fx.App), url);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.StartsWith("/giris", r.Headers.Location!.PathAndQuery, StringComparison.Ordinal);
    }

    [Fact]
    public async Task SahipFormlaFirmaEklerListedeVeDetaydaGorur()
    {
        using var owner = await fx.NewOwnerAsync();
        var vkn = NewVkn();

        var detailUrl = await CreateCompanyAsync(owner, "Işık Gıda Ltd. Şti.", vkn);

        Assert.Matches("^/firmalar/[0-9a-f-]{36}$", detailUrl);
        using var detail = await GetAsync(owner, detailUrl);
        var html = await TextAsync(detail);
        Assert.Equal(HttpStatusCode.OK, detail.StatusCode);
        Assert.Contains("Işık Gıda Ltd. Şti.", html, StringComparison.Ordinal);
        Assert.Contains("İşletme hesabı", html, StringComparison.Ordinal);
        Assert.Contains("Moda Cad. 1", html, StringComparison.Ordinal);

        using var list = await GetAsync(owner, "/firmalar?q=IŞIK");
        Assert.Contains(vkn, await TextAsync(list), StringComparison.Ordinal);
    }

    [Fact]
    public async Task GecersizVergiNumarasiFormdaHataGosterirKayitAcmaz()
    {
        using var owner = await fx.NewOwnerAsync();
        var vkn = NewVkn();
        var wrong = vkn[..9] + (char)('0' + (vkn[9] - '0' + 1) % 10);

        using var r = await SubmitFormAsync(owner, "/firmalar/yeni", CompanyFields("Hatalı", wrong));

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("Vergi/T.C. kimlik numarası geçersiz.", await TextAsync(r), StringComparison.Ordinal);
        using var list = await GetAsync(owner, "/firmalar");
        Assert.DoesNotContain("Hatalı", await TextAsync(list), StringComparison.Ordinal);
    }

    [Fact]
    public async Task AyniVergiNumarasiIkinciKezEklenemez()
    {
        using var owner = await fx.NewOwnerAsync();
        var vkn = NewVkn();
        await CreateCompanyAsync(owner, "Bir", vkn);

        using var r = await SubmitFormAsync(owner, "/firmalar/yeni", CompanyFields("İki", vkn));

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("Bu vergi numarasıyla büroda zaten bir firma var.", await TextAsync(r), StringComparison.Ordinal);
    }

    [Fact]
    public async Task BaskaBuronunFirmasiYokGibiDavranir()
    {
        using var victim = await fx.NewOwnerAsync();
        var vkn = NewVkn();
        var detailUrl = await CreateCompanyAsync(victim, "Gizli Ltd", vkn);
        using var attacker = await fx.NewOwnerAsync();

        using (var r = await GetAsync(attacker, detailUrl))
        {
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
            Assert.DoesNotContain("Gizli Ltd", await TextAsync(r), StringComparison.Ordinal);
        }
        using (var r = await GetAsync(attacker, detailUrl + "/duzenle"))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);

        // Kendi sayfasından aldığı jetonla kurbanın düzenleme adresine POST.
        using (var r = await SubmitFormAsync(attacker, "/firmalar/yeni",
                   [.. CompanyFields("Ele geçirildi", NewVkn()), new("_handler", "firma-duzenle")],
                   postUrl: detailUrl + "/duzenle"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);

        using var still = await GetAsync(victim, detailUrl);
        var html = await TextAsync(still);
        Assert.Contains("Gizli Ltd", html, StringComparison.Ordinal);
        Assert.DoesNotContain("Ele geçirildi", html, StringComparison.Ordinal);
    }

    [Fact]
    public async Task DuzenlemeKaydedilirDetayaDonulur()
    {
        using var owner = await fx.NewOwnerAsync();
        var detailUrl = await CreateCompanyAsync(owner, "Eski Ad", NewVkn());
        var newVkn = NewVkn();

        using var r = await SubmitFormAsync(owner, detailUrl + "/duzenle",
            [.. CompanyFields("Yeni Ad A.Ş.", newVkn), new("_handler", "firma-duzenle")]);

        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        using var detail = await GetAsync(owner, detailUrl);
        var html = await TextAsync(detail);
        Assert.Contains("Yeni Ad A.Ş.", html, StringComparison.Ordinal);
        Assert.Contains(newVkn, html, StringComparison.Ordinal);
    }

    [Fact]
    public async Task BosFirmaOnayliSilinirOnaysizSilinmez()
    {
        using var owner = await fx.NewOwnerAsync();
        var detailUrl = await CreateCompanyAsync(owner, "Yanlış Firma", NewVkn());

        using (var r = await SubmitFormAsync(owner, detailUrl + "/duzenle", [new("_handler", "firma-sil")]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("onay kutusunu", await TextAsync(r), StringComparison.Ordinal);
        }
        using (var r = await GetAsync(owner, detailUrl))
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);

        using (var r = await SubmitFormAsync(owner, detailUrl + "/duzenle", [new("_handler", "firma-sil"), new("DeleteConfirm", "true")]))
        {
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            Assert.EndsWith("/firmalar?silindi=1", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        }
        using (var r = await GetAsync(owner, detailUrl))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
    }

    [Fact]
    public async Task BaskasininFirmasiSilinemez()
    {
        using var victim = await fx.NewOwnerAsync();
        var detailUrl = await CreateCompanyAsync(victim, "Kurban Ltd", NewVkn());
        using var attacker = await fx.NewOwnerAsync();

        // Kendi sayfasından aldığı jetonla kurbanın düzenleme adresine silme POST'u.
        using (var r = await SubmitFormAsync(attacker, "/firmalar/yeni",
                   [new("_handler", "firma-sil"), new("DeleteConfirm", "true"), new("DeleteVersion", "0")],
                   postUrl: detailUrl + "/duzenle"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);

        using var still = await GetAsync(victim, detailUrl);
        Assert.Equal(HttpStatusCode.OK, still.StatusCode);
    }

    [Fact]
    public async Task DuzenlemeFormuMevcutBilgilerleAcilir()
    {
        using var owner = await fx.NewOwnerAsync();
        var vkn = NewVkn();
        var detailUrl = await CreateCompanyAsync(owner, "Dolu Form", vkn);

        using var r = await GetAsync(owner, detailUrl + "/duzenle");
        var html = await TextAsync(r);

        Assert.Contains($"value=\"{vkn}\"", html, StringComparison.Ordinal);
        Assert.Contains("value=\"Dolu Form\"", html, StringComparison.Ordinal);
    }

    [Fact]
    public async Task OlmayanFirma404()
    {
        using var owner = await fx.NewOwnerAsync();
        using var r = await GetAsync(owner, $"/firmalar/{Guid.CreateVersion7()}");
        Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
    }

    [Fact]
    public async Task TanimsizDefterTuruFormdanGecmez()
    {
        using var owner = await fx.NewOwnerAsync();
        using var r = await SubmitFormAsync(owner, "/firmalar/yeni",
            [.. CompanyFields("Tuhaf Defter", NewVkn()).Where(f => f.Key != "Input.BookType"), new("Input.BookType", "99")]);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        using var list = await GetAsync(owner, "/firmalar");
        Assert.DoesNotContain("Tuhaf Defter", await TextAsync(list), StringComparison.Ordinal);
    }

    private static readonly System.Text.RegularExpressions.Regex InviteCode =
        new("""data-test="davet-kodu">(?<code>[A-Z0-9]{10})<""", System.Text.RegularExpressions.RegexOptions.None, TimeSpan.FromSeconds(1));

    [Fact]
    public async Task MusavirDavetKoduOlusturur()
    {
        using var owner = await fx.NewOwnerAsync();
        var detailUrl = await CreateCompanyAsync(owner, "Davetli Ltd", NewVkn());

        using var r = await SubmitFormAsync(owner, detailUrl, [new("_handler", "davet")]);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var code = InviteCode.Match(await TextAsync(r)).Groups["code"].Value;
        Assert.Matches("^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{10}$", code);
        await using var scope = fx.App.Services.CreateAsyncScope();
        Assert.True(await scope.ServiceProvider.GetRequiredService<Mizan.Infrastructure.Companies.InviteService>().IsUsableAsync(code, Ct));

        // Sayfa yeniden açılınca kod görünmez (yalnız özeti saklanır).
        using var again = await GetAsync(owner, detailUrl);
        Assert.DoesNotContain(code, await TextAsync(again), StringComparison.Ordinal);
    }

    [Fact]
    public async Task BaskaBuronunFirmasinaDavetUretilemez()
    {
        using var victim = await fx.NewOwnerAsync();
        var victimUrl = await CreateCompanyAsync(victim, "Kurban Ltd", NewVkn());
        using var attacker = await fx.NewOwnerAsync();
        var ownUrl = await CreateCompanyAsync(attacker, "Saldırgan Ltd", NewVkn());

        using var r = await SubmitFormAsync(attacker, ownUrl, [new("_handler", "davet")], postUrl: victimUrl);

        // Firma görülemediğinden form hiç çizilmez: Blazor bilinmeyen form için 400 döner.
        Assert.Contains(r.StatusCode, new[] { HttpStatusCode.BadRequest, HttpStatusCode.NotFound });
        Assert.DoesNotMatch(InviteCode, await TextAsync(r));
        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<Mizan.Infrastructure.Persistence.MizanDbContext>();
        var victimId = Guid.Parse(victimUrl.Split('/')[2], System.Globalization.CultureInfo.InvariantCulture);
        Assert.False(await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions.AnyAsync(
            db.CompanyInvites, i => i.CompanyId == victimId, Ct));
    }
}
