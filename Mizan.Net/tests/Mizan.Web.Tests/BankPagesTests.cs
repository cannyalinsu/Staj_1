using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.RegularExpressions;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Banka sayfası uçtan uca: ekstre yükleme, öneriyle ve elle hesapla fişe dönüştürme, tekrar yüklemede çoğalmama, başkasına 404.
public partial class BankPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static readonly byte[] November = Encoding.UTF8.GetBytes(
        "Tarih;Açıklama;Tutar;Bakiye\n" +
        "01.11.2026;EFT ÜCRETİ 111;-8,50;991,50\n" +
        "03.11.2026;GELEN EFT ALFA;12.000,00;12.991,50\n" +
        "04.11.2026;KİRA ÖDEMESİ;-15.000,00;-2.008,50\n");

    private static async Task<string> TextAsync(HttpResponseMessage r) => WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static async Task<string> PageAsync(HttpClient client, string url)
    {
        using var r = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return await TextAsync(r);
    }

    private static async Task<Guid> CreateCompanyAsync(HttpClient client)
    {
        using var r = await SubmitFormAsync(client, "/firmalar/yeni",
        [
            new("Input.Name", "Bankalı Ltd"), new("Input.TaxId", NewVkn()), new("Input.BookType", "Balance"),
            new("Input.TaxOffice", "Kadıköy"), new("Input.Address", "Moda Cad. 1"),
        ]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return Guid.Parse(r.Headers.Location!.OriginalString.Split('/')[^1]);
    }

    /// <summary>Sayfadaki gizli alanlarla (antiforgery, satır kimlikleri) ekstre dosyasını yükler.</summary>
    private static async Task<HttpResponseMessage> UploadAsync(HttpClient client, string url, byte[] data, string account = "102.01")
    {
        var html = await PageAsync(client, url);
        using var form = new MultipartFormDataContent();
        var token = Hidden().Matches(html).First(m => m.Groups["name"].Value == "__RequestVerificationToken");
        form.Add(new StringContent(WebUtility.HtmlDecode(token.Groups["value"].Value)), "__RequestVerificationToken");
        form.Add(new StringContent("ekstre"), "_handler");
        form.Add(new StringContent(account), "Hesap");
        var file = new ByteArrayContent(data);
        file.Headers.ContentType = new MediaTypeHeaderValue("text/csv");
        form.Add(file, "Dosya", "kasim.csv");
        return await client.PostAsync(new Uri(url, UriKind.Relative), form, Ct);
    }

    [Fact]
    public async Task EkstreYuklenirOneriyleVeElleFiseDonusur()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        var url = $"/firmalar/{companyId}/banka";

        using (var r = await UploadAsync(owner, url, November))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            var html = await TextAsync(r);
            Assert.Contains("3 hareket eklendi.", html, StringComparison.Ordinal);
            Assert.Contains("KİRA ÖDEMESİ", html, StringComparison.Ordinal);
            Assert.Contains("value=\"770\"", html, StringComparison.Ordinal);   // EFT ücretine öneri
            Assert.Contains("kasim.csv", html, StringComparison.Ordinal);
        }

        // Ücret öneriyle, kira elle yazılan hesapla; gelen EFT seçilmedi.
        using (var r = await SubmitFormAsync(owner, url,
        [
            new("_handler", "hareketler"), new("Form.Action", "isle"),
            new("Form.Lines[0].Selected", "true"),
            new("Form.Lines[2].Selected", "true"), new("Form.Lines[2].Account", "770.01"),
        ]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            var html = await TextAsync(r);
            Assert.Contains("2 hareket fişe dönüştü.", html, StringComparison.Ordinal);
            Assert.Contains("1 bekleyen hareket", html, StringComparison.Ordinal);
        }

        var entries = await PageAsync(owner, $"/firmalar/{companyId}/fisler?yil=2026");
        Assert.Contains("KİRA ÖDEMESİ", entries, StringComparison.Ordinal);
        Assert.Contains("EFT ÜCRETİ 111", entries, StringComparison.Ordinal);
        var posted = await PageAsync(owner, $"{url}?durum=islenen");
        Assert.Contains("770.01", posted, StringComparison.Ordinal);
        Assert.Contains("href=\"/fisler/", posted, StringComparison.Ordinal);

        using (var r = await UploadAsync(owner, url, November))
            Assert.Contains("Yeni hareket yok", await TextAsync(r), StringComparison.Ordinal);
    }

    [Fact]
    public async Task OkunamayanDosyaAnlasilirHataBaskasina404()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        var url = $"/firmalar/{companyId}/banka";

        using (var r = await UploadAsync(owner, url, "%PDF-1.7"u8.ToArray()))
            Assert.Contains("PDF ekstre okunamıyor", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await UploadAsync(owner, url, November, account: "100"))
            Assert.Contains("Banka hesabı 102", await TextAsync(r), StringComparison.Ordinal);

        using var attacker = await fx.NewOwnerAsync();
        using (var r = await attacker.GetAsync(new Uri(url, UriKind.Relative), Ct))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);

        // Kendi sayfasının jetonuyla kurbanın adresine yükleme: eklenmez.
        var own = await CreateCompanyAsync(attacker);
        var html = await PageAsync(attacker, $"/firmalar/{own}/banka");
        using var form = new MultipartFormDataContent();
        var token = Hidden().Matches(html).First(m => m.Groups["name"].Value == "__RequestVerificationToken");
        form.Add(new StringContent(WebUtility.HtmlDecode(token.Groups["value"].Value)), "__RequestVerificationToken");
        form.Add(new StringContent("ekstre"), "_handler");
        form.Add(new StringContent("102.01"), "Hesap");
        form.Add(new ByteArrayContent(November), "Dosya", "kasim.csv");
        using (var r = await attacker.PostAsync(new Uri(url, UriKind.Relative), form, Ct))
            Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);   // sayfa bulunamadığı için form da yok (400)
        Assert.Contains("İşlenmeyi bekleyen hareket yok", await PageAsync(owner, url), StringComparison.Ordinal);
    }

    [GeneratedRegex("""<input type="hidden" name="(?<name>[^"]+)" value="(?<value>[^"]*)""")]
    private static partial Regex Hidden();
}
