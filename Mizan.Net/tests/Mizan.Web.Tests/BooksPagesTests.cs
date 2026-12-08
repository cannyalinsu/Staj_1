using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;
using Mizan.Infrastructure.Records;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Defter sayfaları uçtan uca: yevmiye/mizan/muavin/tablolar, beyanname taslakları, bordro, cari; yalnız firmanın müşavirine.
public class BooksPagesTests(WebAppFixture fx)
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

    private sealed record Owner(HttpClient Client, Guid UserId, Guid CompanyId) : IDisposable
    {
        public void Dispose() => Client.Dispose();
    }

    private static long Ms(int y, int m, int d) => new DateTimeOffset(y, m, d, 0, 0, 0, TimeSpan.FromHours(3)).ToUnixTimeMilliseconds();

    /// <summary>
    /// Aralık 2026: onaylı vadeli alış (1.000 + 200 KDV) ve satış (3.000 + 600 KDV, Ayşe Market), asgari ücretli bir çalışan,
    /// 12.000 TL'lik 4 yıllık demirbaş, Ayşe Market'ten 1.000 TL banka tahsilatı ve bir bozuk kayıt.
    /// </summary>
    private async Task<Owner> SeedAsync()
    {
        var email = NewEmail();
        var client = Client(fx.App);
        using (var r = await RegisterAsync(client, email)) Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        await using var scope = fx.App.Services.CreateAsyncScope();
        var sp = scope.ServiceProvider;
        var userId = await sp.GetRequiredService<MizanDbContext>().Users.Where(u => u.Email == email).Select(u => u.Id).SingleAsync(Ct);
        var companies = sp.GetRequiredService<CompanyService>();
        var office = Assert.Single(await companies.OwnedOfficesAsync(userId, Ct));
        var companyId = await companies.CreateAsync(userId, office.Id, new CompanyInput("Defter Ltd", NewVkn(), BookType.Balance, false, null, null), Ct);

        var docs = sp.GetRequiredService<DocumentService>();
        var market = NewVkn();
        foreach (var data in new[]
        {
            new DocumentData(Direction.Purchase, DocType.EInvoice, "Selçuk Ecza", NewVkn(), null, "A1", null, null, new DateOnly(2026, 12, 3),
                [new VatLine(20, 1000, 200)], 1200, Payment.Credit, Category.Other),
            new DocumentData(Direction.Sale, DocType.EArchive, "Ayşe Market", market, null, "S1", null, null, new DateOnly(2026, 12, 5),
                [new VatLine(20, 3000, 600)], 3600, Payment.Credit, Category.Other),
        })
        {
            var id = await docs.CreateAsync(userId, companyId, DocSource.Manual, data, submit: true, Ct);
            await docs.ApproveOneAsync(userId, id, (await docs.GetAsync(userId, id, Ct))!.Version, Ct);
        }

        var records = sp.GetRequiredService<RecordService>();
        await records.SaveAsync(userId, companyId, RecordKind.Employee, Guid.NewGuid(),
            $$"""{"companyId":"c","name":"Ali Kaya","gross":33030,"start":{{Ms(2026, 1, 1)}},"incentive":"none"}""", Ct);
        await records.SaveAsync(userId, companyId, RecordKind.Asset, Guid.NewGuid(),
            $$"""{"companyId":"c","name":"Dizüstü","cost":12000,"date":{{Ms(2026, 3, 1)}},"life":4,"method":"straight"}""", Ct);
        await records.SaveAsync(userId, companyId, RecordKind.Move, Guid.NewGuid(),
            $$"""{"companyId":"c","kind":"collection","method":"bank","partyName":"Ayşe Market","partyTaxId":"{{market}}","date":{{Ms(2026, 12, 10)}},"amount":1000}""", Ct);
        await records.SaveAsync(userId, companyId, RecordKind.Asset, Guid.NewGuid(), """{"name":"tarihsiz"}""", Ct);
        return new Owner(client, userId, companyId);
    }

    [Fact]
    public async Task MusavirDefterBeyannameBordroVeCariyiGorur()
    {
        using var o = await SeedAsync();
        var root = $"/firmalar/{o.CompanyId}";

        var mizan = await PageAsync(o.Client, $"{root}/defter?sekme=mizan&yil=2026&ay=12");
        Assert.Contains("data-test=\"mizan\"", mizan, StringComparison.Ordinal);
        Assert.Contains("Yurt içi satışlar", mizan, StringComparison.Ordinal);
        Assert.Contains("Personele borçlar", mizan, StringComparison.Ordinal);
        Assert.Contains("1 yan kayıt okunamadı", mizan, StringComparison.Ordinal);

        var journal = await PageAsync(o.Client, $"{root}/defter?yil=2026&ay=12");
        Assert.Contains("Aralık bordrosu", journal, StringComparison.Ordinal);
        Assert.Contains("Yıl sonu amortisman", journal, StringComparison.Ordinal);
        Assert.Contains("Ayşe Market · Tahsilat", journal, StringComparison.Ordinal);

        var ledger = await PageAsync(o.Client, $"{root}/defter?sekme=muavin&yil=2026&ay=12&hesap=120");
        Assert.Contains("data-test=\"muavin\"", ledger, StringComparison.Ordinal);
        Assert.Contains("₺2.600,00 B", ledger, StringComparison.Ordinal);   // 3.600 satış − 1.000 tahsilat

        var tables = await PageAsync(o.Client, $"{root}/defter?sekme=tablolar&yil=2026");
        Assert.Contains("data-test=\"bilanco\"", tables, StringComparison.Ordinal);

        var returns = await PageAsync(o.Client, $"{root}/beyanname?ay=2026-12");
        Assert.Contains("KDV Beyannamesi (KDV-1) taslağı", returns, StringComparison.Ordinal);
        Assert.Contains("Ödenecek: <strong class=\"num\">₺400,00</strong>", returns, StringComparison.Ordinal);   // 600 hesaplanan − 200 indirilecek
        Assert.Contains("Muhtasar ve Prim Hizmet Beyannamesi taslağı", returns, StringComparison.Ordinal);

        var payroll = await PageAsync(o.Client, $"{root}/bordro?ay=2026-12");
        Assert.Contains("Ali Kaya", payroll, StringComparison.Ordinal);
        Assert.Contains("₺28.075,50", payroll, StringComparison.Ordinal);

        var cari = await PageAsync(o.Client, $"{root}/cari");
        Assert.Contains("₺2.600,00 alacağımız", cari, StringComparison.Ordinal);
        Assert.Contains("₺1.200,00 borcumuz", cari, StringComparison.Ordinal);

        var assets = await PageAsync(o.Client, $"{root}/kayitlar/demirbas");
        Assert.Contains("₺3.000,00", assets, StringComparison.Ordinal);   // 12.000 / 4 yıl

        Assert.Contains("data-test=\"takvim\"", await PageAsync(o.Client, root), StringComparison.Ordinal);
        Assert.Contains("Hatırlatmalar", await PageAsync(o.Client, "/"), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("defter")]
    [InlineData("beyanname")]
    [InlineData("bordro")]
    [InlineData("cari")]
    public async Task BaskasiDefterleriGoremez(string page)
    {
        using var o = await SeedAsync();
        var url = $"/firmalar/{o.CompanyId}/{page}";

        using var stranger = await fx.NewOwnerAsync();
        using (var r = await stranger.GetAsync(new Uri(url, UriKind.Relative), Ct))
        {
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
            Assert.DoesNotContain("Ayşe Market", await TextAsync(r), StringComparison.Ordinal);
        }
        using var anonymous = Client(fx.App);
        using (var r = await anonymous.GetAsync(new Uri(url, UriKind.Relative), Ct)) Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);
    }
}
