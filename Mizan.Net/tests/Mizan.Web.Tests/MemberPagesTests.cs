using System.Net;
using System.Net.Http.Headers;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;
using Mizan.Tests.Shared;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Web'de mükellef bölümü uçtan uca: masa, belge yükleme, elle giriş, taslak/gönderme, soruya yanıt, kiracı ayrımı.
public partial class MemberPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static Task<HttpResponseMessage> GetAsync(HttpClient client, string url) =>
        client.GetAsync(new Uri(url, UriKind.Relative), Ct);

    private sealed record Setup(HttpClient Owner, Guid OwnerId, HttpClient Member, Guid MemberId, Guid CompanyId) : IDisposable
    {
        public void Dispose()
        {
            Owner.Dispose();
            Member.Dispose();
        }
    }

    /// <summary>Büro sahibi, bürosunda firma ve davet koduyla kayıt olup web'de oturum açmış mükellef.</summary>
    private async Task<Setup> SetupAsync()
    {
        var ownerEmail = NewEmail();
        var owner = Client(fx.App);
        using (var r = await RegisterAsync(owner, ownerEmail)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var ownerId = await db.Users.Where(u => u.Email == ownerEmail).Select(u => u.Id).SingleAsync(Ct);
        var companies = scope.ServiceProvider.GetRequiredService<CompanyService>();
        var office = Assert.Single(await companies.OwnedOfficesAsync(ownerId, Ct));
        var companyId = await companies.CreateAsync(ownerId, office.Id,
            new CompanyInput("Deniz Kırtasiye", NewVkn(), BookType.Business, false, null, null), Ct);
        var invite = await scope.ServiceProvider.GetRequiredService<InviteService>().CreateAsync(ownerId, companyId, Ct);

        var memberEmail = NewEmail();
        var created = await scope.ServiceProvider.GetRequiredService<MemberRegistration>()
            .RegisterAsync("Deniz Kaya", memberEmail, "uzun-bir-sifre-1", invite.Code, Ct);
        Assert.True(created.Succeeded);
        var memberId = await db.Users.Where(u => u.Email == memberEmail).Select(u => u.Id).SingleAsync(Ct);
        var member = Client(fx.App);
        using (var r = await LoginAsync(member, memberEmail, "uzun-bir-sifre-1")) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return new Setup(owner, ownerId, member, memberId, companyId);
    }

    [Fact]
    public async Task MasadaFirmaOzetiVeSonGunlerMusavirdeYok()
    {
        using var s = await SetupAsync();
        using (var r = await GetAsync(s.Member, "/"))
        {
            var html = await TextAsync(r);
            Assert.Contains("Firmalarım", html, StringComparison.Ordinal);
            Assert.Contains("Deniz Kırtasiye", html, StringComparison.Ordinal);
            Assert.Contains("İşletme", html, StringComparison.Ordinal);
            Assert.Contains("(bu ay beyan edilir)", html, StringComparison.Ordinal);
        }
        using (var r = await GetAsync(s.Owner, "/"))
            Assert.DoesNotContain("Firmalarım", await TextAsync(r), StringComparison.Ordinal);
    }

    private async Task<Document> DocAsync(Guid id)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Documents.AsNoTracking().SingleAsync(d => d.Id == id, Ct);
    }

    private async Task<int> CountAsync(Guid companyId)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Documents.CountAsync(d => d.CompanyId == companyId, Ct);
    }

    private static Guid IdFrom(HttpResponseMessage r) =>
        Guid.Parse(DocLink().Match(r.Headers.Location!.OriginalString).Groups[1].Value, System.Globalization.CultureInfo.InvariantCulture);

    /// <summary>Formu GET ile açar, gizli alanlarıyla birlikte dosyayı multipart olarak gönderir.</summary>
    private static async Task<HttpResponseMessage> UploadAsync(HttpClient client, string url, string fileName, byte[] data,
        IEnumerable<KeyValuePair<string, string>>? fields = null, string? handler = null)
    {
        using var page = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        page.EnsureSuccessStatusCode();
        var html = await page.Content.ReadAsStringAsync(Ct);
        var given = (fields ?? []).ToList();
        if (handler is not null) given.Add(new("_handler", handler));

        // Sayfadaki gizli alanlar (aynı ad bir kez; verilen alan onları ezer).
        var hidden = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (Match m in HiddenInput().Matches(html))
            hidden[WebUtility.HtmlDecode(m.Groups["name"].Value)] = WebUtility.HtmlDecode(m.Groups["value"].Value);
        using var form = new MultipartFormDataContent();
        foreach (var (key, value) in hidden.Where(h => given.All(g => g.Key != h.Key)).Concat(given))
            form.Add(new StringContent(value), key);
        var file = new ByteArrayContent(data);
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, handler is null ? "Dosya" : "NewFile", fileName);
        return await client.PostAsync(new Uri(url, UriKind.Relative), form, Ct);
    }

    private static IEnumerable<KeyValuePair<string, string>> Fields(string action, string total = "1.180,00", string? date = "2026-12-03",
        string baseAmount = "1.000,00", string vat = "", string taxId = "")
    {
        yield return new("_handler", "belge");
        yield return new("Input.Direction", "Purchase");
        yield return new("Input.Type", "Receipt");
        if (date is not null) yield return new("Input.Date", date);
        yield return new("Input.PartyName", "Kalem Dünyası");
        yield return new("Input.PartyTaxId", taxId);
        yield return new("Input.Number", "0042");
        yield return new("Input.Lines[0].Rate", "20");
        yield return new("Input.Lines[0].Base", baseAmount);
        yield return new("Input.Lines[0].Vat", vat);
        yield return new("Input.Lines[1].Rate", "20");
        yield return new("Input.Lines[1].Base", "");
        yield return new("Input.Lines[1].Vat", "");
        yield return new("Input.Total", total);
        yield return new("Input.Payment", "Cash");
        yield return new("Input.Category", "Office");
        yield return new("Input.Action", action);
    }

    [Fact]
    public async Task MukellefKendiMasasiniGorurMusavirEkranlariKapali()
    {
        using var s = await SetupAsync();

        using (var home = await GetAsync(s.Member, "/"))
        {
            var html = await TextAsync(home);
            Assert.Contains("Belge yükle", html, StringComparison.Ordinal);
            Assert.Contains("Belgelerim", html, StringComparison.Ordinal);
            Assert.DoesNotContain("Onay kuyruğu", html, StringComparison.Ordinal);
            Assert.DoesNotContain("href=\"/firmalar\"", html, StringComparison.Ordinal);
        }
        foreach (var url in new[] { "/kuyruk", "/firmalar", $"/firmalar/{s.CompanyId}", $"/firmalar/{s.CompanyId}/kuyruk", "/firmalar/yeni" })
        {
            using var r = await GetAsync(s.Member, url);
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            Assert.StartsWith("https://localhost/?", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        }

        using var ownerHome = await GetAsync(s.Owner, "/");
        Assert.Contains("Onay kuyruğu", await TextAsync(ownerHome), StringComparison.Ordinal);
    }

    [Fact]
    public async Task ElleGirilenBelgeTaslakKaydedilirSonraGonderilir()
    {
        using var s = await SetupAsync();

        using var saved = await SubmitFormAsync(s.Member, "/belgelerim/yeni", Fields("kaydet", total: ""));
        Assert.Equal(HttpStatusCode.Redirect, saved.StatusCode);
        var id = IdFrom(saved);
        var draft = await DocAsync(id);
        Assert.Equal(DocStatus.Draft, draft.Status);
        Assert.Equal(DocSource.Manual, draft.Source);
        Assert.Equal(new VatLine(20, 1000m, 200m), Assert.Single(draft.Lines));   // KDV orandan hesaplandı
        Assert.Equal(1200m, draft.Total);                                          // toplam satırlardan
        Assert.Equal(Category.Office, draft.Category);
        Assert.Equal(s.MemberId, draft.CreatedBy);

        using (var page = await GetAsync(s.Member, $"/belgelerim/{id}"))
        {
            var html = await TextAsync(page);
            Assert.Contains("value=\"1.000,00\"", html, StringComparison.Ordinal);
            Assert.Contains("Taslağı sil", html, StringComparison.Ordinal);
        }

        using var sent = await SubmitFormAsync(s.Member, $"/belgelerim/{id}", Fields("gonder", total: "1.200,00"));
        Assert.Equal(HttpStatusCode.Redirect, sent.StatusCode);
        Assert.EndsWith("/belgelerim?gonderildi=1", sent.Headers.Location!.OriginalString, StringComparison.Ordinal);
        Assert.Equal(DocStatus.Sent, (await DocAsync(id)).Status);

        // Müşavir kuyruğunda görür; mükellef artık düzenleyemez.
        using (var inbox = await GetAsync(s.Owner, $"/firmalar/{s.CompanyId}/kuyruk"))
            Assert.Contains("Kalem Dünyası", await TextAsync(inbox), StringComparison.Ordinal);
        using (var page = await GetAsync(s.Member, $"/belgelerim/{id}"))
        {
            var html = await TextAsync(page);
            Assert.DoesNotContain("Müşavire gönder", html, StringComparison.Ordinal);
            Assert.Contains("Belge müşavirinizde.", html, StringComparison.Ordinal);
        }
        using var list = await GetAsync(s.Member, "/belgelerim?durum=musavirde");
        Assert.Contains("Kalem Dünyası", await TextAsync(list), StringComparison.Ordinal);
    }

    [Fact]
    public async Task GecersizGirisKaydedilmez()
    {
        using var s = await SetupAsync();

        using (var r = await SubmitFormAsync(s.Member, "/belgelerim/yeni", Fields("gonder", date: null)))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("Tarihi girin.", await TextAsync(r), StringComparison.Ordinal);
        }
        using (var r = await SubmitFormAsync(s.Member, "/belgelerim/yeni", Fields("kaydet", baseAmount: "12.5")))
            Assert.Contains("1. KDV satırındaki tutarı 1.234,56 biçiminde yazın.", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(s.Member, "/belgelerim/yeni",
                   Fields("kaydet", taxId: "12345")))
            Assert.Contains("Vergi no 10 haneli VKN", await TextAsync(r), StringComparison.Ordinal);

        Assert.Equal(0, await CountAsync(s.CompanyId));
    }

    [Fact]
    public async Task FotografYuklenirMetaVeriAtilirFormaGecilir()
    {
        using var s = await SetupAsync();

        using var r = await UploadAsync(s.Member, "/belge-yukle", "fis.png", TestFiles.Png());
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("?yuklendi=1", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        var id = IdFrom(r);
        var doc = await DocAsync(id);
        Assert.Equal((DocStatus.Draft, FileKind.Png, DocType.Receipt), (doc.Status, doc.FileKind, doc.Type));

        using (var page = await GetAsync(s.Member, r.Headers.Location!.PathAndQuery))
        {
            var html = await TextAsync(page);
            Assert.Contains("Dosya yüklendi ama okunamadı.", html, StringComparison.Ordinal);
            Assert.Contains($"/belgeler/{id}/gorsel", html, StringComparison.Ordinal);
        }
        using var image = await GetAsync(s.Member, $"/belgeler/{id}/gorsel");
        Assert.Equal("image/png", image.Content.Headers.ContentType?.MediaType);
        Assert.Equal(TestFiles.Png(withMetadata: false), await image.Content.ReadAsByteArrayAsync(Ct));
        Assert.Contains("sandbox", image.Headers.GetValues("Content-Security-Policy").Single(), StringComparison.Ordinal);

        // Mükellefin taslağını müşavir de görür (görüntü ucu firma yetkisiyle).
        using var ownerImage = await GetAsync(s.Owner, $"/belgeler/{id}/gorsel");
        Assert.Equal(HttpStatusCode.OK, ownerImage.StatusCode);
    }

    [Fact]
    public async Task PdfVeXmlIndirilirGoruntuDegil()
    {
        using var s = await SetupAsync();

        using var pdf = await UploadAsync(s.Member, "/belge-yukle", "fatura.pdf", TestFiles.Pdf(), [new("Yon", "Sale")]);
        var pdfId = IdFrom(pdf);
        var doc = await DocAsync(pdfId);
        Assert.Equal((FileKind.Pdf, DocType.EArchive, Direction.Sale), (doc.FileKind, doc.Type, doc.Direction));

        using (var file = await GetAsync(s.Member, $"/belgeler/{pdfId}/dosya"))
        {
            Assert.Equal("application/pdf", file.Content.Headers.ContentType?.MediaType);
            Assert.Equal("attachment", file.Content.Headers.ContentDisposition?.DispositionType);
        }
        using (var image = await GetAsync(s.Member, $"/belgeler/{pdfId}/gorsel"))
            Assert.Equal(HttpStatusCode.NotFound, image.StatusCode);
        using (var page = await GetAsync(s.Member, $"/belgelerim/{pdfId}"))
            Assert.Contains("PDF'i indir", await TextAsync(page), StringComparison.Ordinal);

        using var xml = await UploadAsync(s.Member, "/belge-yukle", "fatura.xml", TestFiles.Ubl());
        Assert.Equal(FileKind.Xml, (await DocAsync(IdFrom(xml))).FileKind);
    }

    [Fact]
    public async Task EFaturaXmlOkunurFirmaninKestigiSatisOlur()
    {
        using var s = await SetupAsync();
        string own;
        await using (var scope = fx.App.Services.CreateAsyncScope())
            own = await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Companies.Where(c => c.Id == s.CompanyId).Select(c => c.TaxId).SingleAsync(Ct);
        var ubl = TestFiles.Ubl("<cbc:ProfileID>TEMELFATURA</cbc:ProfileID><cbc:ID>ABC2026000000007</cbc:ID><cbc:IssueDate>2026-12-01</cbc:IssueDate>"
            + $"<cac:AccountingSupplierParty><cac:Party><cac:PartyIdentification><cbc:ID schemeID=\"VKN\">{own}</cbc:ID></cac:PartyIdentification>"
            + "<cac:PartyName><cbc:Name>Deniz Kırtasiye</cbc:Name></cac:PartyName></cac:Party></cac:AccountingSupplierParty>"
            + "<cac:AccountingCustomerParty><cac:Party><cac:PartyIdentification><cbc:ID schemeID=\"TCKN\">10000000146</cbc:ID></cac:PartyIdentification>"
            + "<cac:Person><cbc:FirstName>Ayşe</cbc:FirstName><cbc:FamilyName>Demir</cbc:FamilyName></cac:Person></cac:Party></cac:AccountingCustomerParty>"
            + "<cac:TaxTotal><cac:TaxSubtotal><cbc:TaxableAmount>100.00</cbc:TaxableAmount><cbc:TaxAmount>20.00</cbc:TaxAmount><cbc:Percent>20</cbc:Percent>"
            + "<cac:TaxCategory><cac:TaxScheme><cbc:TaxTypeCode>0015</cbc:TaxTypeCode></cac:TaxScheme></cac:TaxCategory></cac:TaxSubtotal></cac:TaxTotal>"
            + "<cac:LegalMonetaryTotal><cbc:PayableAmount>120.00</cbc:PayableAmount></cac:LegalMonetaryTotal>");

        using var r = await UploadAsync(s.Member, "/belge-yukle", "fatura.xml", ubl, [new("Yon", "Purchase")]);
        var doc = await DocAsync(IdFrom(r));
        Assert.Equal((DocSource.Xml, Direction.Sale, DocType.EInvoice), (doc.Source, doc.Direction, doc.Type));
        Assert.Equal(("Ayşe Demir", "10000000146", "ABC2026000000007"), (doc.PartyName, doc.PartyTaxId, doc.Number));
        Assert.Equal((120m, new DateOnly(2026, 12, 1)), (doc.Total, doc.Date));
        Assert.Empty(doc.Uncertain);

        using var page = await GetAsync(s.Member, $"/belgelerim/{doc.Id}");
        var html = await TextAsync(page);
        Assert.Contains("Ayşe Demir", html, StringComparison.Ordinal);
        Assert.Contains("120,00", html, StringComparison.Ordinal);
        using var uploaded = await GetAsync(s.Member, $"/belgelerim/{doc.Id}?yuklendi=1");
        Assert.Contains("bilgiler xml'den okundu (imzası denetlenmedi)", await TextAsync(uploaded), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("fis.png", "<html><script>alert(1)</script></html>", "geçerli bir PNG değil")]
    [InlineData("fis.svg", "<svg onload=alert(1)>", "Yalnız JPEG, PNG, PDF ya da XML")]
    [InlineData("fatura.xml", "<!DOCTYPE x [<!ENTITY e SYSTEM \"file:///etc/passwd\">]><x>&e;</x>", "UBL-TR")]
    [InlineData("fatura.pdf", "%PDF-1.4 /OpenAction << /S /JavaScript /JS (alert) >> %%EOF", "betik")]
    public async Task UygunsuzDosyaReddedilir(string name, string content, string message)
    {
        using var s = await SetupAsync();

        using var r = await UploadAsync(s.Member, "/belge-yukle", name, System.Text.Encoding.UTF8.GetBytes(content));

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains(message, await TextAsync(r), StringComparison.Ordinal);
        Assert.Equal(0, await CountAsync(s.CompanyId));
    }

    [Fact]
    public async Task BuyukDosyaReddedilir()
    {
        using var s = await SetupAsync();

        using var r = await UploadAsync(s.Member, "/belge-yukle", "fis.jpg", new byte[DocumentFile.MaxImageBytes + 10]);

        Assert.Contains("JPEG en çok 2 MB olabilir.", await TextAsync(r), StringComparison.Ordinal);
        Assert.Equal(0, await CountAsync(s.CompanyId));
    }

    [Fact]
    public async Task SoruGelenBelgeDuzeltilipYenidenGonderilir()
    {
        using var s = await SetupAsync();
        using var saved = await SubmitFormAsync(s.Member, "/belgelerim/yeni", Fields("kaydet"));
        var id = IdFrom(saved);
        using (var sent = await SubmitFormAsync(s.Member, $"/belgelerim/{id}", Fields("gonder", total: "1.200,00")))
            Assert.Equal(HttpStatusCode.Redirect, sent.StatusCode);

        using (var ask = await SubmitFormAsync(s.Owner, $"/belgeler/{id}", [new("_handler", "soru"), new("AskNote", "Fişin Z no'su nedir?")]))
            Assert.Equal(HttpStatusCode.Redirect, ask.StatusCode);

        using (var home = await GetAsync(s.Member, "/"))
            Assert.Contains("Fişin Z no'su nedir?", await TextAsync(home), StringComparison.Ordinal);
        using (var page = await GetAsync(s.Member, $"/belgelerim/{id}"))
        {
            var html = await TextAsync(page);
            Assert.Contains("Müşavirinizin sorusu:", html, StringComparison.Ordinal);
            Assert.Contains("Müşavire gönder", html, StringComparison.Ordinal);
        }

        // Sorulan belgede dosya da değiştirilebilir (daha net fotoğraf).
        using (var file = await UploadAsync(s.Member, $"/belgelerim/{id}", "fis.jpg", TestJpeg.Make(), handler: "dosya"))
            Assert.Equal(HttpStatusCode.Redirect, file.StatusCode);
        Assert.True((await DocAsync(id)).HasImage);

        using var again = await SubmitFormAsync(s.Member, $"/belgelerim/{id}", Fields("gonder", total: "1.200,00", baseAmount: "1.000"));
        Assert.Equal(HttpStatusCode.Redirect, again.StatusCode);
        Assert.Equal(DocStatus.Sent, (await DocAsync(id)).Status);
    }

    [Fact]
    public async Task MukellefMusavirBelgeSayfasindanKendiFormunaGider()
    {
        using var s = await SetupAsync();
        using var saved = await SubmitFormAsync(s.Member, "/belgelerim/yeni", Fields("kaydet"));
        var id = IdFrom(saved);

        using var r = await GetAsync(s.Member, $"/belgeler/{id}");

        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.EndsWith($"/belgelerim/{id}", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
    }

    [Fact]
    public async Task TaslakSilinir()
    {
        using var s = await SetupAsync();
        using var r = await UploadAsync(s.Member, "/belge-yukle", "fis.jpg", TestJpeg.Make());
        var id = IdFrom(r);

        using var deleted = await SubmitFormAsync(s.Member, $"/belgelerim/{id}", [new("_handler", "sil")]);

        Assert.Equal(HttpStatusCode.Redirect, deleted.StatusCode);
        Assert.Equal(0, await CountAsync(s.CompanyId));
        Assert.Empty(Directory.Exists(Path.Combine(fx.ImageRoot, s.CompanyId.ToString("N")))
            ? Directory.GetFiles(Path.Combine(fx.ImageRoot, s.CompanyId.ToString("N")))
            : []);
    }

    [Fact]
    public async Task BaskaFirmaninBelgesiGorulmezDegistirilemez()
    {
        using var victim = await SetupAsync();
        using var up = await UploadAsync(victim.Member, "/belge-yukle", "fis.png", TestFiles.Png());
        var id = IdFrom(up);
        using var attacker = await SetupAsync();

        using (var r = await GetAsync(attacker.Member, $"/belgelerim/{id}"))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        foreach (var url in new[] { $"/belgeler/{id}/gorsel", $"/belgeler/{id}/dosya" })
        {
            using var r = await GetAsync(attacker.Member, url);
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        }

        // Kendi formunun jetonuyla başka firmaya belge açma ve dosya yükleme.
        using (var r = await UploadAsync(attacker.Member, "/belge-yukle", "fis.png", TestFiles.Png(), [new("Firma", victim.CompanyId.ToString())]))
            Assert.Contains("Firma seçin.", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(attacker.Member, "/belgelerim/yeni", [.. Fields("kaydet"), new("Input.CompanyId", victim.CompanyId.ToString())]))
            Assert.Contains("Firma seçin.", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(attacker.Member, "/belgelerim/yeni", Fields("kaydet"), postUrl: $"/belgelerim/{id}"))
            Assert.True(r.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.BadRequest, $"durum {r.StatusCode}");

        Assert.Equal(1, await CountAsync(victim.CompanyId));
        Assert.Equal(0, await CountAsync(attacker.CompanyId));
        Assert.Equal(DocStatus.Draft, (await DocAsync(id)).Status);
    }

    [GeneratedRegex(@"/belgelerim/([0-9a-f-]{36})")]
    private static partial Regex DocLink();

    [GeneratedRegex("""<input type="hidden" name="(?<name>[^"]+)" value="(?<value>[^"]*)""")]
    private static partial Regex HiddenInput();
}
