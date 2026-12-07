using System.Net;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;
using Mizan.Web.Exports;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Aktarım uçtan uca: indirme, kiracı ayrımı, aktarıldı işareti, büronun dosya biçimi ayarı.
public class ExportPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<string> TextAsync(HttpResponseMessage r) =>
        WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct));

    private static Task<HttpResponseMessage> GetAsync(HttpClient client, string url) =>
        client.GetAsync(new Uri(url, UriKind.Relative), Ct);

    private sealed record Owner(HttpClient Client, Guid UserId, Guid CompanyId) : IDisposable
    {
        public void Dispose() => Client.Dispose();
    }

    private async Task<Owner> OwnerWithCompanyAsync()
    {
        var email = NewEmail();
        var client = Client(fx.App);
        using (var r = await RegisterAsync(client, email)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var userId = await db.Users.Where(u => u.Email == email).Select(u => u.Id).SingleAsync(Ct);
        var companies = scope.ServiceProvider.GetRequiredService<CompanyService>();
        var office = Assert.Single(await companies.OwnedOfficesAsync(userId, Ct));
        var companyId = await companies.CreateAsync(userId, office.Id,
            new CompanyInput("Aktarım Ltd", NewVkn(), BookType.Balance, false, null, null), Ct);
        return new Owner(client, userId, companyId);
    }

    /// <summary>Aralık 2026 tarihli onaylı alış.</summary>
    private async Task<Guid> ApprovedAsync(Owner o, string number = "G7K2026000101520")
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        var docs = scope.ServiceProvider.GetRequiredService<DocumentService>();
        var data = new DocumentData(Direction.Purchase, DocType.EInvoice, "Selçuk Ecza", NewVkn(), null, number, null, null,
            new DateOnly(2026, 12, 3), [VatLine.FromGross(20, 1200m)], 1200m, Payment.Credit, Category.Other);
        var id = await docs.CreateAsync(o.UserId, o.CompanyId, DocSource.Manual, data, submit: true, Ct);
        var view = await docs.GetAsync(o.UserId, id, Ct);
        await docs.ApproveOneAsync(o.UserId, id, view!.Version, Ct);
        return id;
    }

    private async Task<DocStatus> StatusAsync(Guid id)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Documents
            .Where(d => d.Id == id).Select(d => d.Status).SingleAsync(Ct);
    }

    [Fact]
    public async Task MusavirExcelVeCsvIndirirBaskasiGoremez()
    {
        using var o = await OwnerWithCompanyAsync();
        await ApprovedAsync(o);

        using (var r = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/yevmiye?ay=2026-12"))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Equal("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", r.Content.Headers.ContentType?.MediaType);
            Assert.Equal("yevmiye-2026-12.xlsx", r.Content.Headers.ContentDisposition?.FileNameStar ?? r.Content.Headers.ContentDisposition?.FileName);
            Assert.True(r.Headers.CacheControl?.NoStore);
        }
        using (var r = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/kdv-listesi?ay=2026-12&bicim=csv"))
        {
            var text = Encoding.UTF8.GetString(await r.Content.ReadAsByteArrayAsync(Ct));
            Assert.Contains("Toplam İndirilecek KDV Tutarı", text, StringComparison.Ordinal);
            Assert.Contains(";G7K;2026000101520;", text, StringComparison.Ordinal);
            Assert.Contains("2026/12", text, StringComparison.Ordinal);
        }

        using var stranger = await fx.NewOwnerAsync();
        using (var r = await GetAsync(stranger, $"/firmalar/{o.CompanyId}/aktarim/yevmiye?ay=2026-12")) Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(stranger, $"/firmalar/{o.CompanyId}/aktarim")) Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/bilanco?ay=2026-12")) Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/yevmiye?ay=2026-13")) Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/yevmiye?ay=2026-12&bicim=pdf")) Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);

        using var anonymous = Client(fx.App);
        using (var r = await GetAsync(anonymous, $"/firmalar/{o.CompanyId}/aktarim/yevmiye?ay=2026-12"))
            Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);
    }

    [Fact]
    public async Task SayfaOzetGosterirAktarildiIsaretler()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await ApprovedAsync(o);
        var url = $"/firmalar/{o.CompanyId}/aktarim?ay=2026-12";

        using (var page = await GetAsync(o.Client, url))
        {
            var html = await TextAsync(page);
            Assert.Contains("Aralık 2026", html, StringComparison.Ordinal);
            Assert.Contains($"/firmalar/{o.CompanyId}/aktarim/faturalar?ay=2026-12&bicim=xlsx", html, StringComparison.Ordinal);
            Assert.Contains("1 belgeyi aktarıldı yap", html, StringComparison.Ordinal);
        }

        using var r = await SubmitFormAsync(o.Client, url, [new("_handler", "isaretle")]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Contains("isaretlendi=1", r.Headers.Location!.ToString(), StringComparison.Ordinal);
        Assert.Equal(DocStatus.Exported, await StatusAsync(id));

        // İşaretli belge bir daha fatura listesine girmez (istenmedikçe).
        using var csv = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/faturalar?ay=2026-12&bicim=csv");
        Assert.Single((await csv.Content.ReadAsStringAsync(Ct)).Split('\n', StringSplitOptions.RemoveEmptyEntries));
    }

    [Fact]
    public async Task BaskaBuroIsaretleyemez()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await ApprovedAsync(o);
        using var stranger = await OwnerWithCompanyAsync();
        // Kendi firmasının formunu alıp başka firmanın adresine gönderir.
        using var r = await SubmitFormAsync(stranger.Client, $"/firmalar/{stranger.CompanyId}/aktarim?ay=2026-12",
            [new("_handler", "isaretle")], postUrl: $"/firmalar/{o.CompanyId}/aktarim?ay=2026-12");
        // Firma görünmediği için form hiç çizilmez: istek reddedilir (400/404), belge değişmez.
        Assert.Contains(r.StatusCode, new[] { HttpStatusCode.NotFound, HttpStatusCode.BadRequest });
        Assert.Equal(DocStatus.Approved, await StatusAsync(id));
    }

    [Fact]
    public async Task AntiforgerysizIsaretlemeReddedilir()
    {
        using var o = await OwnerWithCompanyAsync();
        var id = await ApprovedAsync(o);
        using var content = new FormUrlEncodedContent([new("_handler", "isaretle"), new("MarkMonth", "2026-12")]);
        using var r = await o.Client.PostAsync(new Uri($"/firmalar/{o.CompanyId}/aktarim", UriKind.Relative), content, Ct);
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Equal(DocStatus.Approved, await StatusAsync(id));
    }

    [Fact]
    public async Task BuroSahibiBicimiAyarlarIndirmeOnaUyar()
    {
        using var o = await OwnerWithCompanyAsync();
        await ApprovedAsync(o);

        using (var bad = await SubmitFormAsync(o.Client, "/aktarim-ayarlari", [new("Input.Action", "kaydet"), new("Input.AccountMap", "191 -> 191.08")]))
            Assert.Contains("Hesap eşlemesi 1. satır", await TextAsync(bad), StringComparison.Ordinal);

        // Yalnız hesap kodu ve borç, ters sırada; virgül ayraç; 191 → 191.08.
        var fields = new List<KeyValuePair<string, string>>
        {
            new("Input.Action", "kaydet"),
            new("Input.Separator", "virgul"),
            new("Input.Header", "true"),
            new("Input.AccountMap", "191 = 191.08"),
        };
        using (var page = await GetAsync(o.Client, "/aktarim-ayarlari"))
        {
            var html = await TextAsync(page);
            Assert.Contains("Toplam İndirilecek KDV Tutarı", html, StringComparison.Ordinal);
        }
        var journal = Enum.GetValues<JournalField>().ToList();
        for (var i = 0; i < journal.Count; i++)
        {
            fields.Add(new($"Input.Journal[{i}].Field", journal[i].ToString()));
            if (journal[i] is JournalField.Account or JournalField.Debit)
            {
                fields.Add(new($"Input.Journal[{i}].Include", "true"));
                fields.Add(new($"Input.Journal[{i}].Order", journal[i] == JournalField.Debit ? "1" : "2"));
            }
        }
        // Öteki listelerde ilk sütun dahil (onay kutuları gizli alan değil, formla gelmez).
        fields.Add(new("Input.Invoices[0].Include", "true"));
        fields.Add(new("Input.VatList[0].Include", "true"));
        using (var saved = await SubmitFormAsync(o.Client, "/aktarim-ayarlari", fields))
            Assert.True(saved.StatusCode == HttpStatusCode.Redirect, System.Text.RegularExpressions.Regex.Match(await TextAsync(saved), "role=\"alert\">(.*?)</div>", System.Text.RegularExpressions.RegexOptions.Singleline).Groups[1].Value);

        using var csv = await GetAsync(o.Client, $"/firmalar/{o.CompanyId}/aktarim/yevmiye?ay=2026-12&bicim=csv");
        var text = Encoding.UTF8.GetString(await csv.Content.ReadAsByteArrayAsync(Ct));
        var lines = text.TrimStart('﻿').Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal("Borç,Hesap Kodu", lines[0]);
        Assert.Contains("200.00,191.08", lines, StringComparer.Ordinal); // ondalık virgül işaretli gelmedi

        using (var reset = await SubmitFormAsync(o.Client, "/aktarim-ayarlari", [new("Input.Action", "sifirla")]))
            Assert.Equal(HttpStatusCode.Redirect, reset.StatusCode);
        await using var scope = fx.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        Assert.Null(await db.Offices.Where(x => x.Members.Any(m => m.UserId == o.UserId)).Select(x => x.ExportSettings).SingleAsync(Ct));
    }

    [Fact]
    public void HesapEslemesiOkunur()
    {
        var errors = new List<string>();
        var map = ExportSettingsForm.ParseAccountMap("191 = 191.08\r\n# not\n\n320=320.01.001\n", errors);
        Assert.Empty(errors);
        Assert.Equal(new Dictionary<string, string> { ["191"] = "191.08", ["320"] = "320.01.001" }, map);

        ExportSettingsForm.ParseAccountMap("191 = =HYPERLINK()\n191", errors);
        Assert.Equal(2, errors.Count);
    }

    [Fact]
    public void FormdaSiraVeBosBaslikVarsayilan()
    {
        var form = ExportSettingsForm.From(Guid.Empty, ExportSettings.Default);
        foreach (var r in form.Invoices) r.Include = false;
        var number = form.Invoices.Single(r => r.Field == nameof(InvoiceField.Number));
        var date = form.Invoices.Single(r => r.Field == nameof(InvoiceField.Date));
        (number.Include, number.Order, number.Header) = (true, 1, "  ");
        (date.Include, date.Order, date.Header) = (true, 2, "Tarih");
        form.VatList.ForEach(r => r.Include = false);

        var errors = new List<string>();
        Assert.Null(form.ToSettings(errors));
        Assert.Contains("İndirilecek KDV listesi: en az bir sütun seçin.", errors);

        form.VatList[0].Include = true;
        errors.Clear();
        var s = form.ToSettings(errors)!;
        Assert.Equal([new(InvoiceField.Number, "Fatura No"), new Column<InvoiceField>(InvoiceField.Date, "Tarih")], s.Invoices.Columns);
        Assert.Equal(ExportSettings.Default.Journal.Encode(), s.Journal.Encode());
    }
}
