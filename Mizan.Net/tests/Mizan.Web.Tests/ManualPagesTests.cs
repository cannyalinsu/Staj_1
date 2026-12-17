using System.Net;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Elle fiş ve dönem kilidi sayfaları uçtan uca: form, borç = alacak denetimi, defterde görünme, kilit, başkasına 404.
public class ManualPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static async Task<string> PageAsync(HttpClient client, string url)
    {
        using var r = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return await TextAsync(r);
    }

    /// <summary>Formla firma ekler, firmanın kimliğini döndürür.</summary>
    private static async Task<Guid> CreateCompanyAsync(HttpClient client)
    {
        using var r = await SubmitFormAsync(client, "/firmalar/yeni",
        [
            new("Input.Name", "Fişli Ltd"), new("Input.TaxId", NewVkn()), new("Input.BookType", "Balance"),
            new("Input.TaxOffice", "Kadıköy"), new("Input.Address", "Moda Cad. 1"),
        ]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        return Guid.Parse(r.Headers.Location!.OriginalString.Split('/')[^1]);
    }

    private static KeyValuePair<string, string>[] Fields(string date, string debit, string credit) =>
    [
        new("_handler", "fis"), new("Input.Action", "kaydet"),
        new("Input.Date", date), new("Input.Description", "Kasım banka masrafı"),
        new("Input.Lines[0].Account", "770"), new("Input.Lines[0].Debit", debit),
        new("Input.Lines[1].Account", "102.01"), new("Input.Lines[1].Credit", credit), new("Input.Lines[1].Note", "Ziraat"),
    ];

    [Fact]
    public async Task FisFormlaGirilirDefterdeGorunur()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);

        using (var r = await SubmitFormAsync(owner, $"/firmalar/{companyId}/fisler/yeni", Fields("2026-11-30", "1.250,50", "1.250,50")))
        {
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            Assert.EndsWith($"/firmalar/{companyId}/fisler?yil=2026", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        }
        var list = await PageAsync(owner, $"/firmalar/{companyId}/fisler?yil=2026");
        Assert.Contains("Kasım banka masrafı", list, StringComparison.Ordinal);
        Assert.Contains("1.250,50", list, StringComparison.Ordinal);

        var journal = await PageAsync(owner, $"/firmalar/{companyId}/defter?yil=2026&ay=11");
        Assert.Contains("Fiş · Kasım banka masrafı", journal, StringComparison.Ordinal);
        Assert.Contains("href=\"/fisler/", journal, StringComparison.Ordinal);
    }

    [Fact]
    public async Task DengesizFisKaydedilmezFarkGosterilir()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);

        using var r = await SubmitFormAsync(owner, $"/firmalar/{companyId}/fisler/yeni", Fields("2026-11-30", "100", "90"));
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var html = await TextAsync(r);
        Assert.Contains("eşit değil", html, StringComparison.Ordinal);
        Assert.Contains("fark 10,00", html, StringComparison.Ordinal);
        Assert.Contains("Bu yıl elle fiş yok", await PageAsync(owner, $"/firmalar/{companyId}/fisler?yil=2026"), StringComparison.Ordinal);
    }

    [Fact]
    public async Task KilitliDonemeFisGirilmezKilitKaldirilinca()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        var listUrl = $"/firmalar/{companyId}/fisler";

        using (var r = await SubmitFormAsync(owner, listUrl, [new("_handler", "kilit"), new("LockMonth", "2026-10"), new("LockAction", "kilitle")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("31.10.2026", await PageAsync(owner, listUrl), StringComparison.Ordinal);

        using (var r = await SubmitFormAsync(owner, $"{listUrl}/yeni", Fields("2026-10-15", "100", "100")))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("kilitli", await TextAsync(r), StringComparison.Ordinal);
        }
        using (var r = await SubmitFormAsync(owner, $"{listUrl}/yeni", Fields("2026-11-01", "100", "100")))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        using (var r = await SubmitFormAsync(owner, listUrl, [new("_handler", "kilit"), new("LockAction", "kaldir")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("Kilit yok", await PageAsync(owner, listUrl), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(owner, $"{listUrl}/yeni", Fields("2026-10-15", "100", "100")))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
    }

    [Fact]
    public async Task CokBuyukTutarHataVerirSayfaCokmez()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        const string huge = "70000000000000000000000000000";
        using var r = await SubmitFormAsync(owner, $"/firmalar/{companyId}/fisler/yeni",
            [.. Fields("2026-11-30", huge, huge), new("Input.Lines[2].Account", "100"), new("Input.Lines[2].Debit", huge)]);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Contains("tutar geçersiz", WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct)), StringComparison.Ordinal);
    }

    [Fact]
    public async Task BaskaBuroFisleriGoremezDegistiremez()
    {
        using var victim = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(victim);
        using (var r = await SubmitFormAsync(victim, $"/firmalar/{companyId}/fisler/yeni", Fields("2026-11-30", "100", "100")))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var list = await PageAsync(victim, $"/firmalar/{companyId}/fisler?yil=2026");
        var fis = System.Text.RegularExpressions.Regex.Match(list, "href=\"/fisler/([0-9a-f-]{36})\"").Groups[1].Value;
        var edit = await PageAsync(victim, $"/fisler/{fis}");
        var version = System.Text.RegularExpressions.Regex.Match(edit, "name=\"DeleteVersion\" value=\"([0-9]+)\"").Groups[1].Value;
        Assert.NotEmpty(version);

        using var attacker = await fx.NewOwnerAsync();
        foreach (var url in new[] { $"/firmalar/{companyId}/fisler", $"/firmalar/{companyId}/fisler/yeni", $"/fisler/{fis}" })
        {
            using var r = await attacker.GetAsync(new Uri(url, UriKind.Relative), Ct);
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        }

        // Kendi formunun jetonuyla kurbanın adreslerine POST: fiş eklenmez, kilit konmaz, fiş silinmez.
        var ownCompany = await CreateCompanyAsync(attacker);
        using (var r = await SubmitFormAsync(attacker, $"/firmalar/{ownCompany}/fisler/yeni", Fields("2026-11-29", "5", "5"),
                   postUrl: $"/firmalar/{companyId}/fisler/yeni"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);
        using (var r = await SubmitFormAsync(attacker, $"/firmalar/{ownCompany}/fisler",
                   [new("_handler", "kilit"), new("LockMonth", "2026-11"), new("LockAction", "kilitle")], postUrl: $"/firmalar/{companyId}/fisler"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);
        using (var r = await SubmitFormAsync(attacker, $"/firmalar/{ownCompany}/fisler/yeni",
                   [new("_handler", "fis-sil"), new("DeleteVersion", version)], postUrl: $"/fisler/{fis}"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);
        // Kurbanın gerçek sürümüyle düzenleme: tutar değişmez.
        using (var r = await SubmitFormAsync(attacker, $"/firmalar/{ownCompany}/fisler/yeni",
                   [.. Fields("2026-11-30", "7", "7"), new("Input.Version", version)], postUrl: $"/fisler/{fis}"))
            Assert.NotEqual(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("100,00", await PageAsync(victim, $"/fisler/{fis}"), StringComparison.Ordinal);

        var after = await PageAsync(victim, $"/firmalar/{companyId}/fisler?yil=2026");
        Assert.Contains("Kilit yok", after, StringComparison.Ordinal);
        Assert.Single(System.Text.RegularExpressions.Regex.Matches(after, "href=\"/fisler/"));
    }

    [Fact]
    public async Task DefterRaporlariExcelVeCsvIninYabanciya404()
    {
        using var owner = await fx.NewOwnerAsync();
        var companyId = await CreateCompanyAsync(owner);
        using (var r = await SubmitFormAsync(owner, $"/firmalar/{companyId}/fisler/yeni", Fields("2026-11-30", "1.250,50", "1.250,50")))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        Assert.Contains("/defter/indir?sekme=mizan&yil=2026&ay=11", await PageAsync(owner, $"/firmalar/{companyId}/defter?sekme=mizan&yil=2026&ay=11"),
            StringComparison.Ordinal);
        foreach (var view in new[] { "yevmiye", "mizan", "tablolar", "fisler" })
        {
            using var xlsx = await owner.GetAsync(new Uri($"/firmalar/{companyId}/defter/indir?sekme={view}&yil=2026&ay=11", UriKind.Relative), Ct);
            Assert.Equal(HttpStatusCode.OK, xlsx.StatusCode);
            Assert.Equal("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", xlsx.Content.Headers.ContentType!.MediaType);
            Assert.Equal($"{view}-2026-11.xlsx", xlsx.Content.Headers.ContentDisposition!.FileNameStar ?? xlsx.Content.Headers.ContentDisposition.FileName);
        }

        using var csv = await owner.GetAsync(new Uri($"/firmalar/{companyId}/defter/indir?sekme=muavin&yil=2026&ay=0&hesap=770&bicim=csv", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.OK, csv.StatusCode);
        var text = await csv.Content.ReadAsStringAsync(Ct);
        Assert.Contains("Tarih (770 ", text, StringComparison.Ordinal);
        Assert.Equal("30.11.2026;Fiş · Kasım banka masrafı;1250,50;0,00;1250,50;B", text.Split('\n')[1]);

        using var bad = await owner.GetAsync(new Uri($"/firmalar/{companyId}/defter/indir?sekme=hepsi&yil=2026&ay=0", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.NotFound, bad.StatusCode);
        using var stranger = await fx.NewOwnerAsync();
        using var other = await stranger.GetAsync(new Uri($"/firmalar/{companyId}/defter/indir?sekme=yevmiye&yil=2026&ay=0", UriKind.Relative), Ct);
        Assert.Equal(HttpStatusCode.NotFound, other.StatusCode);
    }
}
