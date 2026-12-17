using System.Net;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Büro işleri sayfaları uçtan uca: beyan durumu işaretleme, ücret planı/tahakkuk/tahsilat, iş açma/tamamlama; başkasına 404.
public class OfficeWorkPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> PageAsync(HttpClient client, string url)
    {
        using var r = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));
    }

    private static async Task<Guid> CreateCompanyAsync(HttpClient client, string name)
    {
        using var r = await SubmitFormAsync(client, "/firmalar/yeni",
            [new("Input.Name", name), new("Input.TaxId", NewVkn()), new("Input.BookType", "Balance")]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return Guid.Parse(r.Headers.Location!.OriginalString.Split('/')[^1]);
    }

    [Fact]
    public async Task BeyanVerildiIsaretlenirGeriAlinir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner, "Beyanlı Ltd");
        const string url = "/beyan-durumu?ay=2026-11";
        var html = await PageAsync(owner, url);
        Assert.Contains("Beyanlı Ltd", html, StringComparison.Ordinal);
        Assert.Contains("Kasım 2026 dönemi", html, StringComparison.Ordinal);

        using (var r = await SubmitFormAsync(owner, url, [new("Hucre", $"{companyId}|Vat|verildi"), new("Gun", "2026-12-20")]))
        {
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            Assert.EndsWith("/beyan-durumu?ay=2026-11", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        }
        Assert.Contains("Verildi 20.12.2026", await PageAsync(owner, url), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(owner, url, [new("Hucre", $"{companyId}|Vat|geri")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.DoesNotContain("Verildi 20.12.2026", await PageAsync(owner, url), StringComparison.Ordinal);

        using var stranger = await fx.NewOwnerAsync();
        Assert.DoesNotContain("Beyanlı Ltd", await PageAsync(stranger, url), StringComparison.Ordinal);
        // Kendi firması olan yabancı, başkasının firmasını işaretleyemez.
        await CreateCompanyAsync(stranger, "Yabancı Ltd");
        using (var forged = await SubmitFormAsync(stranger, url, [new("Hucre", $"{companyId}|Vat|verildi"), new("Gun", "2026-12-20")]))
        {
            Assert.Equal(HttpStatusCode.OK, forged.StatusCode);
            Assert.Contains("Firma bulunamadı", WebUtility.HtmlDecode(await forged.Content.ReadAsStringAsync(Ct)), StringComparison.Ordinal);
        }
        Assert.DoesNotContain("Verildi 20.12.2026", await PageAsync(owner, url), StringComparison.Ordinal);
    }

    [Fact]
    public async Task UcretPlaniTahakkukVeTahsilat()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner, "Ücretli Ltd");
        var account = $"/ucretler/{companyId}";
        using (var r = await SubmitFormAsync(owner, account, [new("_handler", "plan"), new("PlanAmount", "5.000"), new("PlanSince", "2026-11")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        using (var r = await SubmitFormAsync(owner, "/ucretler", [new("Ay", "2026-11")]))
            Assert.EndsWith("/ucretler?eklendi=1", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(owner, account,
            [new("_handler", "hareket"), new("EntryKind", "Payment"), new("EntryDate", "2026-12-03"), new("EntryAmount", "1.500,50"), new("EntryNote", "Havale")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        var html = await PageAsync(owner, account);
        Assert.Contains("Kasım 2026 ücreti", html, StringComparison.Ordinal);
        Assert.Matches(@"data-test=""bakiye"">₺3\.499,50", html);
        Assert.Contains("Ücretli Ltd", await PageAsync(owner, "/ucretler"), StringComparison.Ordinal);

        using var stranger = await fx.NewOwnerAsync();
        using var other = await stranger.GetAsync(new Uri(account, UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.NotFound, other.StatusCode);
        Assert.DoesNotContain("Ücretli Ltd", await PageAsync(stranger, "/ucretler"), StringComparison.Ordinal);
    }

    [Fact]
    public async Task IsAcilirTamamlanirSilinir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner, "İşli Ltd");
        using (var r = await SubmitFormAsync(owner, "/isler/yeni",
            [new("_handler", "is"), new("Input.Title", "Kasım KDV"), new("Input.Company", companyId.ToString()), new("Input.Due", "2026-12-28")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var list = await PageAsync(owner, "/isler");
        Assert.Contains("Kasım KDV", list, StringComparison.Ordinal);
        Assert.Contains("İşli Ltd", list, StringComparison.Ordinal);
        var toggle = System.Text.RegularExpressions.Regex.Match(list, @"name=""Toggle"" value=""(?<v>[^""]+)""").Groups["v"].Value;
        using (var r = await SubmitFormAsync(owner, "/isler", [new("Toggle", toggle)]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("Açık iş yok", await PageAsync(owner, "/isler"), StringComparison.Ordinal);
        Assert.Contains("Kasım KDV", await PageAsync(owner, "/isler?goster=biten"), StringComparison.Ordinal);

        var id = toggle.Split('|')[0];
        using var stranger = await fx.NewOwnerAsync();
        using var other = await stranger.GetAsync(new Uri($"/isler/{id}", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.NotFound, other.StatusCode);
        Assert.DoesNotContain("Kasım KDV", await PageAsync(stranger, "/isler?goster=biten"), StringComparison.Ordinal);

        using (var r = await SubmitFormAsync(owner, $"/isler/{id}", [new("_handler", "is-sil")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.DoesNotContain("Kasım KDV", await PageAsync(owner, "/isler?goster=biten"), StringComparison.Ordinal);
    }
}
