using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Companies;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;
using Mizan.Infrastructure.Records;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Firma kayıtları ekranı (demirbaş, personel, cari): mobil kayıtların okunması, kiracı ayrımı, içerik kaçışı.
public class RecordPagesTests(WebAppFixture fx)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    // 2026-02-01 00:00 Türkiye saati.
    private const long Feb1 = 1769893200000;

    private static Task<HttpResponseMessage> GetAsync(HttpClient client, string url) =>
        client.GetAsync(new Uri(url, UriKind.Relative), Ct);

    private sealed record Owner(HttpClient Client, Guid UserId, Guid CompanyId) : IDisposable
    {
        public string Url => $"/firmalar/{CompanyId}/kayitlar";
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
            new CompanyInput("Kayıt Ltd", NewVkn(), BookType.Balance, false, null, null), Ct);
        return new Owner(client, userId, companyId);
    }

    private async Task SaveAsync(Owner o, RecordKind kind, string json)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<RecordService>()
            .SaveAsync(o.UserId, o.CompanyId, kind, Guid.NewGuid(), json, Ct);
    }

    [Fact]
    public async Task UcTurdeKayitlarOkunurToplamlarGosterilir()
    {
        using var o = await OwnerWithCompanyAsync();
        await SaveAsync(o, RecordKind.Asset, $$"""{"name":"Forklift","cost":250000.0,"date":{{Feb1}},"life":5,"method":"declining"}""");
        await SaveAsync(o, RecordKind.Asset, """{"name":"Bozuk"}""");
        await SaveAsync(o, RecordKind.Asset, $$"""{"name":"Taşkın","cost":79228162514264337593543950335,"date":{{Feb1}},"life":5}""");
        await SaveAsync(o, RecordKind.Asset, $$"""{"name":"Taşkın 2","cost":79228162514264337593543950335,"date":{{Feb1}},"life":5}""");
        await SaveAsync(o, RecordKind.Employee, $$"""{"name":"Ayşe Kaya","tckn":"10000000146","title":"Kasiyer","gross":40000.0,"start":{{Feb1}},"incentive":"standard"}""");
        await SaveAsync(o, RecordKind.Employee, $$"""{"name":"Ali Veli","gross":30000.0,"start":0,"end":{{Feb1}}}""");
        await SaveAsync(o, RecordKind.Move, $$"""{"kind":"collection","method":"cheque","partyName":"Çınar A.Ş.","date":{{Feb1}},"amount":1500.25,"status":"open"}""");
        await SaveAsync(o, RecordKind.Move, $$"""{"kind":"payment","method":"bank","partyName":"Deniz Ltd","date":{{Feb1}},"amount":400.0}""");

        using var assets = await GetAsync(o.Client, o.Url);
        var html = WebUtility.HtmlDecode(await assets.Content.ReadAsStringAsync(Ct));
        Assert.Equal(HttpStatusCode.OK, assets.StatusCode);
        Assert.Contains("Forklift", html, StringComparison.Ordinal);
        Assert.Contains("01.02.2026", html, StringComparison.Ordinal);
        Assert.Contains("Azalan bakiyeler", html, StringComparison.Ordinal);
        Assert.Contains("3 kayıt okunamadı", html, StringComparison.Ordinal);

        using var staff = await GetAsync(o.Client, o.Url + "/personel");
        html = WebUtility.HtmlDecode(await staff.Content.ReadAsStringAsync(Ct));
        Assert.Contains("10000000146", html, StringComparison.Ordinal);
        Assert.Contains("2 puan", html, StringComparison.Ordinal);
        Assert.Contains("1 çalışan (1 ayrılmış)", html, StringComparison.Ordinal);
        Assert.True(html.IndexOf("Ayşe Kaya", StringComparison.Ordinal) < html.IndexOf("Ali Veli", StringComparison.Ordinal),
            "çalışanlar ayrılanlardan önce");
        Assert.DoesNotContain("okunamadı", html, StringComparison.Ordinal);

        using var moves = await GetAsync(o.Client, o.Url + "/cari");
        html = WebUtility.HtmlDecode(await moves.Content.ReadAsStringAsync(Ct));
        Assert.Contains("Çınar A.Ş.", html, StringComparison.Ordinal);
        Assert.Contains("Portföyde", html, StringComparison.Ordinal);
        Assert.Matches(@"Tahsilat toplamı</td><td class=""num right"">₺1\.500,25", html);
        Assert.Matches(@"Ödeme toplamı</td><td class=""num right"">₺400,00", html);
    }

    [Fact]
    public async Task MobildenGelenMetinHtmlOlarakCalismaz()
    {
        using var o = await OwnerWithCompanyAsync();
        await SaveAsync(o, RecordKind.Asset, $$"""{"name":"<script>alert(1)</script>","cost":1,"date":{{Feb1}},"life":5}""");

        using var r = await GetAsync(o.Client, o.Url);
        var raw = await r.Content.ReadAsStringAsync(Ct);
        Assert.DoesNotContain("<script>alert(1)", raw, StringComparison.Ordinal);
        Assert.Contains("&lt;script&gt;alert(1)", raw, StringComparison.Ordinal);
    }

    [Fact]
    public async Task BaskaBuronunFirmasiVeBilinmeyenTur404()
    {
        using var o = await OwnerWithCompanyAsync();
        await SaveAsync(o, RecordKind.Employee, $$"""{"name":"Gizli Kişi","tckn":"10000000146","start":{{Feb1}}}""");
        using var stranger = await fx.NewOwnerAsync();

        using var other = await GetAsync(stranger, o.Url + "/personel");
        Assert.Equal(HttpStatusCode.NotFound, other.StatusCode);
        Assert.DoesNotContain("Gizli Kişi", await other.Content.ReadAsStringAsync(Ct), StringComparison.Ordinal);

        using var unknown = await GetAsync(o.Client, o.Url + "/fatura");
        Assert.Equal(HttpStatusCode.NotFound, unknown.StatusCode);

        using var anonymous = await GetAsync(Client(fx.App), o.Url);
        Assert.Equal(HttpStatusCode.Redirect, anonymous.StatusCode);
    }

    private async Task<RecordView?> RecordAsync(Owner o, RecordKind kind, Guid id)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<RecordService>().GetAsync(o.UserId, o.CompanyId, kind, id, Ct);
    }

    [Fact]
    public async Task MusavirWebdenEklerDuzeltirSilerTelefonunAlaniKorunur()
    {
        using var o = await OwnerWithCompanyAsync();
        using (var r = await SubmitFormAsync(o.Client, o.Url + "/cari/yeni",
        [
            new("_handler", "kayit"), new("Input.Kind", "payment"), new("Input.MoveMethod", "cheque"), new("Input.Name", "Tedarik AŞ"),
            new("Input.TaxId", ""), new("Input.Date", "2026-02-01"), new("Input.Amount", "1.500,25"), new("Input.Due", "2026-03-01"),
            new("Input.Ref", "Ç-7"), new("Input.Status", "open"), new("Input.SettledAt", ""), new("Input.Note", ""),
        ]))
        {
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
            Assert.EndsWith("/kayitlar/cari", r.Headers.Location!.OriginalString, StringComparison.Ordinal);
        }
        await using (var scope = fx.App.Services.CreateAsyncScope())
        {
            var list = await scope.ServiceProvider.GetRequiredService<RecordService>().ListAsync(o.UserId, o.CompanyId, RecordKind.Move, Ct);
            var added = RecordContent.Move(Assert.Single(list).Id, list[0].Data)!;
            Assert.Equal((MoveKind.Payment, MoveMethod.Cheque, "Tedarik AŞ", 1500.25m, new DateOnly(2026, 3, 1)),
                (added.Kind, added.Method, added.PartyName, added.Amount, added.Due!.Value));
        }

        // Telefonun bilmediğimiz alanı ve belgesi web düzeltmesinden sonra da kalır.
        var id = Guid.NewGuid();
        await using (var scope = fx.App.Services.CreateAsyncScope())
            await scope.ServiceProvider.GetRequiredService<RecordService>().SaveAsync(o.UserId, o.CompanyId, RecordKind.Asset, id,
                $$"""{"name":"Forklift","cost":250000.0,"date":{{Feb1}},"life":5,"method":"straight","docId":"d1","yeniAlan":7}""", Ct);
        var edit = $"{o.Url}/demirbas/{id}";
        using (var r = await SubmitFormAsync(o.Client, edit,
        [
            new("_handler", "kayit"), new("Input.Name", "Forklift 2"), new("Input.Date", "2026-02-01"), new("Input.Amount", "260.000"),
            new("Input.Life", "8"), new("Input.Method", "declining"),
        ]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var saved = (await RecordAsync(o, RecordKind.Asset, id))!;
        Assert.Equal(new AssetEntry(id, "Forklift 2", 260000m, new DateOnly(2026, 2, 1), 8, DepreciationMethod.Declining),
            RecordContent.Asset(id, saved.Data));
        using (var doc = System.Text.Json.JsonDocument.Parse(saved.Data))
        {
            Assert.Equal("d1", doc.RootElement.GetProperty("docId").GetString());
            Assert.Equal(7, doc.RootElement.GetProperty("yeniAlan").GetInt32());
        }

        using (var r = await SubmitFormAsync(o.Client, edit, [new("_handler", "kayit-sil"), new("DeleteConfirm", "true")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Null(await RecordAsync(o, RecordKind.Asset, id));
    }

    [Fact]
    public async Task GecersizGirdiVeAradaTelefondanDegisenKayitYazilmaz()
    {
        using var o = await OwnerWithCompanyAsync();
        using (var r = await SubmitFormAsync(o.Client, o.Url + "/personel/yeni",
        [
            new("_handler", "kayit"), new("Input.Name", "Ali"), new("Input.Tckn", "12345678901"), new("Input.Amount", "30.000"),
            new("Input.Date", "2026-02-01"), new("Input.Incentive", "none"),
        ]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("kimlik numarası geçersiz", WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct)), StringComparison.Ordinal);
        }

        var id = Guid.NewGuid();
        await using (var scope = fx.App.Services.CreateAsyncScope())
            await scope.ServiceProvider.GetRequiredService<RecordService>().SaveAsync(o.UserId, o.CompanyId, RecordKind.Employee, id,
                $$"""{"name":"Ayşe","gross":40000.0,"start":{{Feb1}}}""", Ct);
        var edit = $"{o.Url}/personel/{id}";
        // Form açıkken telefon kaydı değiştirdi: eski damgalı gönderim reddedilir.
        using (var r = await SubmitFormAsync(o.Client, edit,
        [
            new("_handler", "kayit"), new("Input.Stamp", "1"), new("Input.Name", "Ayşe K."), new("Input.Amount", "40.000"),
            new("Input.Date", "2026-02-01"), new("Input.Incentive", "none"),
        ]))
        {
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Contains("bu arada değişti", WebUtility.HtmlDecode(await r.Content.ReadAsStringAsync(Ct)), StringComparison.Ordinal);
        }
        Assert.Equal("Ayşe", RecordContent.Employee(id, (await RecordAsync(o, RecordKind.Employee, id))!.Data)!.Name);

        using var stranger = await fx.NewOwnerAsync();
        using var other = await GetAsync(stranger, edit);
        Assert.Equal(HttpStatusCode.NotFound, other.StatusCode);
        using var otherNew = await GetAsync(stranger, o.Url + "/personel/yeni");
        Assert.Equal(HttpStatusCode.NotFound, otherNew.StatusCode);
    }
}
