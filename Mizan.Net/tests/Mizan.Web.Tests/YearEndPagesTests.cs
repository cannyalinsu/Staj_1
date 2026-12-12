using System.Net;
using System.Text.RegularExpressions;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Dönem sonu sayfası uçtan uca: önizleme, kapanış (onaylı), açılışın yeni yıla geçmesi, geri alma, kur değerlemesi, başkasına 404.
public class YearEndPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> PageAsync(HttpClient client, string url)
    {
        using var r = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));
    }

    private static async Task<Guid> CreateCompanyAsync(HttpClient client)
    {
        using var r = await SubmitFormAsync(client, "/firmalar/yeni",
        [
            new("Input.Name", "Kapanış Ltd"), new("Input.TaxId", NewVkn()), new("Input.BookType", "Balance"),
            new("Input.TaxOffice", "Kadıköy"), new("Input.Address", "Moda Cad. 1"),
        ]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return Guid.Parse(r.Headers.Location!.OriginalString.Split('/')[^1]);
    }

    private static async Task FisAsync(HttpClient client, Guid companyId, string date, string debit, string credit, string amount)
    {
        using var r = await SubmitFormAsync(client, $"/firmalar/{companyId}/fisler/yeni",
        [
            new("_handler", "fis"), new("Input.Action", "kaydet"), new("Input.Date", date), new("Input.Description", "Kayıt"),
            new("Input.Lines[0].Account", debit), new("Input.Lines[0].Debit", amount),
            new("Input.Lines[1].Account", credit), new("Input.Lines[1].Credit", amount),
        ]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
    }

    [Fact]
    public async Task OnizlenirKapatilirAcilisGecerGeriAlinir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        await FisAsync(owner, companyId, "2025-01-02", "100", "500", "10.000");
        await FisAsync(owner, companyId, "2025-05-10", "120", "600", "5.000");
        await FisAsync(owner, companyId, "2025-07-20", "770", "100", "2.000");
        var url = $"/firmalar/{companyId}/donem-sonu?yil=2025";

        var preview = await PageAsync(owner, url + "&vergi=750");
        Assert.Contains("2025 gelir tablosu hesaplarının kapanışı", preview, StringComparison.Ordinal);
        Assert.Contains("Dönem net kârı", preview, StringComparison.Ordinal);
        Assert.Contains("₺2.250,00", preview, StringComparison.Ordinal);   // 3.000 kâr − 750 vergi

        // Onaysız gönderim kapatmaz.
        using (var r = await SubmitFormAsync(owner, url + "&vergi=750", [new("_handler", "kapat")]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("Kapanışı onaylayın", WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct)), StringComparison.Ordinal);
        }
        using (var r = await SubmitFormAsync(owner, url + "&vergi=750", [new("_handler", "kapat"), new("CloseConfirm", "true")]))
        {
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            Assert.EndsWith("durum=kapatildi", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        }
        var closed = await PageAsync(owner, url);
        Assert.Contains("2025 yılı kapatıldı.", closed, StringComparison.Ordinal);
        Assert.Contains("2026 açılış fişi", closed, StringComparison.Ordinal);

        // 2026 mizanı açılışla başlar (vergi 370'te, net kâr 590'da); 2025 mizanı kapanış öncesini gösterir.
        var mizan2026 = await PageAsync(owner, $"/firmalar/{companyId}/defter?sekme=mizan&yil=2026");
        Assert.Contains("₺2.250,00 A", mizan2026, StringComparison.Ordinal);
        Assert.Contains("₺750,00 A", mizan2026, StringComparison.Ordinal);
        var mizan2025 = await PageAsync(owner, $"/firmalar/{companyId}/defter?sekme=mizan&yil=2025");
        Assert.Contains("kapanış öncesini gösterir", mizan2025, StringComparison.Ordinal);
        Assert.Contains("₺5.000,00 A", mizan2025, StringComparison.Ordinal);   // 600 satışlar kapanmamış görünür

        // Açılış fişi salt okunur.
        var opening = Regex.Match(closed, "href=\"/fisler/([0-9a-f-]{36})\">2026 açılış fişi").Groups[1].Value;
        var fis = await PageAsync(owner, $"/fisler/{opening}");
        Assert.Contains("yıl sonu kapanışının parçası", fis, StringComparison.Ordinal);
        Assert.DoesNotContain("Fişi sil", fis, StringComparison.Ordinal);

        using (var r = await SubmitFormAsync(owner, url, [new("_handler", "geri-al"), new("UndoConfirm", "true")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var reopened = await PageAsync(owner, url);
        Assert.Contains("kapanışı geri alındı", await PageAsync(owner, url + "&durum=geri-alindi"), StringComparison.Ordinal);
        Assert.Contains("2025 yılını kapat", reopened, StringComparison.Ordinal);
    }

    [Fact]
    public async Task KurDegerlemesiFisOlarakYazilir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        await FisAsync(owner, companyId, "2025-11-02", "102.02", "500", "34.000");
        var url = $"/firmalar/{companyId}/donem-sonu?yil=2025";

        using (var r = await SubmitFormAsync(owner, url,
            [new("_handler", "kur"), new("Fx.Date", "2025-12-31"), new("Fx.Rows[0].Account", "102.02"), new("Fx.Rows[0].Currency", "usd"),
             new("Fx.Rows[0].Amount", "1.000"), new("Fx.Rows[0].Rate", "35,25")]))
        {
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            var location = r.Headers.Location!;
            var fis = await PageAsync(owner, location.IsAbsoluteUri ? location.PathAndQuery : location.OriginalString);
            Assert.Contains("Kur değerlemesi 31.12.2025", fis, StringComparison.Ordinal);
            Assert.Contains("USD 1.000,00 × 35,25", fis, StringComparison.Ordinal);
            Assert.Contains("value=\"646\"", fis, StringComparison.Ordinal);
        }

        using (var r = await SubmitFormAsync(owner, url,
            [new("_handler", "kur"), new("Fx.Date", "2025-12-31"), new("Fx.Rows[0].Account", "102.02"), new("Fx.Rows[0].Currency", "USD"),
             new("Fx.Rows[0].Amount", "1.000"), new("Fx.Rows[0].Rate", "35.25")]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("kur geçersiz", WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct)), StringComparison.Ordinal);
        }
    }

    [Fact]
    public async Task BaskasininFirmasiYok()
    {
        using var victim = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(victim);
        await FisAsync(victim, companyId, "2025-01-02", "100", "500", "10.000");

        using var attacker = await fx.NewOwnerAsync();
        using (var r = await attacker.GetAsync(new Uri($"/firmalar/{companyId}/donem-sonu?yil=2025", UriKind.Relative), Ct))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);

        // Kendi sayfasının jetonuyla kurbanın adresine POST: kapanmaz.
        var own = await CreateCompanyAsync(attacker);
        using (var r = await SubmitFormAsync(attacker, $"/firmalar/{own}/donem-sonu?yil=2025",
                   [new("_handler", "kapat"), new("CloseConfirm", "true")], postUrl: $"/firmalar/{companyId}/donem-sonu?yil=2025"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("2025 yılını kapat", await PageAsync(victim, $"/firmalar/{companyId}/donem-sonu?yil=2025"), StringComparison.Ordinal);
    }
}
