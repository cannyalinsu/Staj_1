using System.Net;
using System.Net.Http.Headers;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Persistence;
using Mizan.Tests.Shared;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Toplu e-Fatura yüklemesi: mükellef ve müşavir XML/zip yükler, belgeler kuyruğa gider, başka firmaya yüklenmez.
public partial class MemberPagesTests
{
    private async Task<string> TaxIdAsync(Guid companyId)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Companies.Where(c => c.Id == companyId)
            .Select(c => c.TaxId).SingleAsync(Ct);
    }

    /// <summary>Toplu yükleme formunu açar, gizli alanlarla birlikte dosyaları gönderir.</summary>
    private static async Task<HttpResponseMessage> BulkAsync(HttpClient client, string url, IEnumerable<(string Name, byte[] Data)> files,
        IEnumerable<KeyValuePair<string, string>>? fields = null)
    {
        using var page = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        page.EnsureSuccessStatusCode();
        var html = await page.Content.ReadAsStringAsync(Ct);
        var given = (fields ?? []).ToList();
        var hidden = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (Match m in HiddenInput().Matches(html))
            hidden[WebUtility.HtmlDecode(m.Groups["name"].Value)] = WebUtility.HtmlDecode(m.Groups["value"].Value);
        using var form = new MultipartFormDataContent();
        foreach (var (key, value) in hidden.Where(h => given.All(g => g.Key != h.Key)).Concat(given))
            form.Add(new StringContent(value), key);
        foreach (var (name, data) in files)
        {
            var file = new ByteArrayContent(data);
            file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
            form.Add(file, "Dosyalar", name);
        }
        return await client.PostAsync(new Uri(url, UriKind.Relative), form, Ct);
    }

    [Fact]
    public async Task TopluYuklenenFaturalarKuyrugaGiderTekrarAtlanir()
    {
        using var s = await SetupAsync();
        var taxId = await TaxIdAsync(s.CompanyId);
        var other = NewVkn();
        var zip = TestFiles.Zip(
            ("alis.xml", TestFiles.Invoice(other, taxId, "A1", "11111111-1111-2222-3333-444444444444")),
            ("satis.xml", TestFiles.Invoice(taxId, other, "S1", "22222222-1111-2222-3333-444444444444")));
        var foreign = TestFiles.Invoice(other, NewVkn(), "Z1", "33333333-1111-2222-3333-444444444444");

        using (var r = await GetAsync(s.Member, "/belge-yukle"))
            Assert.Contains("href=\"/toplu-yukle\"", await r.Content.ReadAsStringAsync(Ct), StringComparison.Ordinal);
        using (var r = await BulkAsync(s.Member, "/toplu-yukle", [("kasim.zip", zip), ("<b>yabanci</b>.xml", foreign)]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            var raw = await r.Content.ReadAsStringAsync(Ct);
            var html = WebUtility.HtmlDecode(raw);
            Assert.Contains("2 fatura yüklendi (1 satış, 1 alış)", html, StringComparison.Ordinal);
            Assert.Contains("Yüklenmeyen dosyalar (1)", html, StringComparison.Ordinal);
            Assert.Contains("Fatura bu firmanın değil", html, StringComparison.Ordinal);
            Assert.Contains("href=\"/belgelerim\"", raw, StringComparison.Ordinal);
            // Dosya adı kaçışlı yazılır.
            Assert.DoesNotContain("<b>yabanci</b>", raw, StringComparison.Ordinal);
        }
        await using (var scope = fx.App.Services.CreateAsyncScope())
        {
            var docs = await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Documents.AsNoTracking()
                .Where(d => d.CompanyId == s.CompanyId).ToListAsync(Ct);
            Assert.Equal(2, docs.Count);
            Assert.All(docs, d => Assert.Equal((DocStatus.Sent, DocSource.Xml), (d.Status, d.Source)));
        }

        // Müşavir aynı zip'i firma sayfasından yükler: hepsi daha önce yüklenmiş; bağlantı kuyruğa gider.
        using (var r = await GetAsync(s.Owner, $"/firmalar/{s.CompanyId}"))
            Assert.Contains($"/toplu-yukle?firma={s.CompanyId}", await r.Content.ReadAsStringAsync(Ct), StringComparison.Ordinal);
        using (var r = await BulkAsync(s.Owner, $"/toplu-yukle?firma={s.CompanyId}", [("kasim.zip", zip)], [new("Firma", s.CompanyId.ToString())]))
        {
            var html = await TextAsync(r);
            Assert.Contains("Yeni fatura yüklenmedi.", html, StringComparison.Ordinal);
            Assert.Contains("Daha önce yüklenmiş 2 fatura atlandı.", html, StringComparison.Ordinal);
        }
        Assert.Equal(2, await CountAsync(s.CompanyId));
    }

    [Fact]
    public async Task TopluYuklemeKullaniciBasinaSinirlanir()
    {
        using var s = await SetupAsync();
        for (var i = 0; i < 3; i++)
        {
            using var ok = await BulkAsync(s.Member, "/toplu-yukle", [("not.txt", "x"u8.ToArray())]);
            Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
        }
        using var r = await BulkAsync(s.Member, "/toplu-yukle", [("not.txt", "x"u8.ToArray())]);
        Assert.Equal(HttpStatusCode.TooManyRequests, r.StatusCode);
        // Sayfayı açmak sınırlanmaz; sınır kullanıcı başınadır.
        using (var page = await GetAsync(s.Member, "/toplu-yukle")) Assert.Equal(HttpStatusCode.OK, page.StatusCode);
        using (var other = await BulkAsync(s.Owner, "/toplu-yukle", [("not.txt", "x"u8.ToArray())]))
            Assert.Equal(HttpStatusCode.OK, other.StatusCode);
    }

    [Fact]
    public async Task TopluYuklemeBaskaFirmayaGitmez()
    {
        using var victim = await SetupAsync();
        using var attacker = await SetupAsync();
        var xml = TestFiles.Invoice(NewVkn(), await TaxIdAsync(victim.CompanyId), "V1");

        using (var r = await BulkAsync(attacker.Member, "/toplu-yukle", [("a.xml", xml)], [new("Firma", victim.CompanyId.ToString())]))
            Assert.Contains("Firma seçin.", await TextAsync(r), StringComparison.Ordinal);
        Assert.Equal(0, await CountAsync(victim.CompanyId));

        // Antiforgery jetonsuz gönderim reddedilir.
        using var form = new MultipartFormDataContent { { new StringContent(victim.CompanyId.ToString()), "Firma" }, { new ByteArrayContent(xml), "Dosyalar", "a.xml" } };
        using (var r = await victim.Member.PostAsync(new Uri("/toplu-yukle", UriKind.Relative), form, Ct))
            Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Equal(0, await CountAsync(victim.CompanyId));
    }
}
