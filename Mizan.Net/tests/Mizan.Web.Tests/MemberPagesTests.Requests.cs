using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Persistence;
using Mizan.Tests.Shared;
using static Mizan.Web.Tests.WebAppFixture;

namespace Mizan.Web.Tests;

// Eksik belge istekleri: müşavir ister, mükellef yükleyerek ya da notla yanıtlar, müşavir kapatır ya da yeniden ister.
public partial class MemberPagesTests
{
    private async Task<DocumentRequest> RequestAsync(Guid id)
    {
        await using var scope = fx.App.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<MizanDbContext>().DocumentRequests.AsNoTracking().SingleAsync(r => r.Id == id, Ct);
    }

    private static async Task<Guid> AskAsync(HttpClient owner, Guid companyId, string title)
    {
        using var r = await SubmitFormAsync(owner, $"/istekler/yeni?firma={companyId}",
            [new("_handler", "istek"), new("Firma", companyId.ToString()), new("Baslik", title), new("Not", "Kasım ayının"), new("SonGun", "2026-12-20")]);
        Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var path = r.Headers.Location!.IsAbsoluteUri ? r.Headers.Location.AbsolutePath : r.Headers.Location.OriginalString;
        return Guid.Parse(path["/istekler/".Length..], System.Globalization.CultureInfo.InvariantCulture);
    }

    [Fact]
    public async Task IstenenBelgeYukleninceIstekYanitlanirMusavirKapatir()
    {
        using var s = await SetupAsync();
        var id = await AskAsync(s.Owner, s.CompanyId, "Kira faturası");

        using (var r = await GetAsync(s.Member, "/"))
            Assert.Contains("Müşavirin istediği belge", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await GetAsync(s.Member, "/istekler"))
        {
            var html = await TextAsync(r);
            Assert.Contains("Kira faturası", html, StringComparison.Ordinal);
            Assert.Contains("20.12.2026", html, StringComparison.Ordinal);
        }

        using (var page = await GetAsync(s.Member, $"/belge-yukle?istek={id}"))
            Assert.Contains("İstenen belge: <strong>Kira faturası</strong>", await TextAsync(page), StringComparison.Ordinal);
        using var up = await UploadAsync(s.Member, $"/belge-yukle?istek={id}", "fis.png", TestFiles.Png());
        Assert.Equal(HttpStatusCode.Redirect, up.StatusCode);
        var docId = IdFrom(up);
        var answered = await RequestAsync(id);
        Assert.Equal((RequestStatus.Answered, docId, s.MemberId), (answered.Status, answered.DocumentId, answered.AnsweredBy));

        using (var r = await GetAsync(s.Owner, "/"))
            Assert.Matches("tile-value\">1</span>\\s*<span class=\"tile-label\">Yanıtlanan belge isteği", await r.Content.ReadAsStringAsync(Ct));
        using (var r = await GetAsync(s.Owner, $"/istekler/{id}"))
            Assert.Contains($"/belgeler/{docId}", await TextAsync(r), StringComparison.Ordinal);

        // Mükellef kapatamaz: sayfada form yok, sahte gönderim çizilmeyen forma gider (400); servis de reddeder (servis testi).
        using (var r = await GetAsync(s.Member, $"/istekler/{id}"))
            Assert.DoesNotContain("Tamamlandı, kapat", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(s.Member, $"/istekler/{id}", [new("_handler", "kapat"), new("CloseVersion", "0")]))
            Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Equal(RequestStatus.Answered, (await RequestAsync(id)).Status);

        using (var r = await SubmitFormAsync(s.Owner, $"/istekler/{id}", [new("_handler", "kapat")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var closed = await RequestAsync(id);
        Assert.Equal((RequestStatus.Closed, false), (closed.Status, closed.Cancelled));
    }

    [Fact]
    public async Task NotlaYanitlanirMusavirYenidenIster()
    {
        using var s = await SetupAsync();
        var id = await AskAsync(s.Owner, s.CompanyId, "Banka ekstresi");

        using (var r = await SubmitFormAsync(s.Member, $"/istekler/{id}", [new("_handler", "yanit")]))
            Assert.Contains("Bir belge seçin ya da not yazın.", await TextAsync(r), StringComparison.Ordinal);
        using (var r = await SubmitFormAsync(s.Member, $"/istekler/{id}", [new("_handler", "yanit"), new("Answer.Reply", "Bu ay hesap hareketi yok.")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.Equal(("Bu ay hesap hareketi yok.", (Guid?)null), ((await RequestAsync(id)).Reply, (await RequestAsync(id)).DocumentId));

        using (var r = await SubmitFormAsync(s.Owner, $"/istekler/{id}", [new("_handler", "yeniden")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        var reopened = await RequestAsync(id);
        Assert.Equal((RequestStatus.Open, (string?)null), (reopened.Status, reopened.Reply));

        // Açık istek kapatılırsa iptal sayılır.
        using (var r = await SubmitFormAsync(s.Owner, $"/istekler/{id}", [new("_handler", "kapat")]))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);
        Assert.True((await RequestAsync(id)).Cancelled);
    }

    [Fact]
    public async Task IstekBaskaBurodanGorulmezMukellefIstekAcamaz()
    {
        using var s = await SetupAsync();
        var id = await AskAsync(s.Owner, s.CompanyId, "Kira faturası");
        using var stranger = await fx.NewOwnerAsync();

        using (var r = await GetAsync(stranger, $"/istekler/{id}"))
            Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        using (var r = await GetAsync(stranger, "/istekler?durum=tumu"))
            Assert.DoesNotContain("Kira faturası", await TextAsync(r), StringComparison.Ordinal);
        // Yabancının yüklemesine istek bağlanmaz (sayfada istek yok sayılır).
        using (var page = await GetAsync(stranger, $"/belge-yukle?istek={id}"))
            Assert.DoesNotContain("Kira faturası", await TextAsync(page), StringComparison.Ordinal);

        using (var r = await GetAsync(s.Member, "/istekler/yeni"))
            Assert.Equal(HttpStatusCode.Redirect, r.StatusCode);

        // Belgenin başka firmadan seçilmesi reddedilir.
        using var other = await SetupAsync();
        using var foreign = await UploadAsync(other.Member, "/belge-yukle", "fis.png", TestFiles.Png());
        using (var r = await SubmitFormAsync(s.Member, $"/istekler/{id}", [new("_handler", "yanit"), new("Answer.DocumentId", IdFrom(foreign).ToString())]))
            Assert.Contains("Seçilen belge bulunamadı.", await TextAsync(r), StringComparison.Ordinal);
        Assert.Equal(RequestStatus.Open, (await RequestAsync(id)).Status);
    }

    [Fact]
    public async Task IstekliYuklemeBaskaFirmayaGitmez()
    {
        using var s = await SetupAsync();
        var id = await AskAsync(s.Owner, s.CompanyId, "Kira faturası");

        // Mükellef aynı büroda ikinci firmayı da görür; isteğin firması dışına gönderim reddedilir.
        Guid second;
        await using (var scope = fx.App.Services.CreateAsyncScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
            var first = await db.Companies.SingleAsync(c => c.Id == s.CompanyId, Ct);
            var company = Mizan.Domain.Companies.Company.Create(first.OfficeId, "Deniz Matbaa", NewVkn(), Mizan.Domain.Companies.BookType.Business,
                DateTimeOffset.UtcNow);
            company.AddMember(s.MemberId);
            db.Companies.Add(company);
            await db.SaveChangesAsync(Ct);
            second = company.Id;
        }

        using var up = await UploadAsync(s.Member, $"/belge-yukle?istek={id}", "fis.png", TestFiles.Png(), [new("Firma", second.ToString())]);
        Assert.NotEqual(HttpStatusCode.Redirect, up.StatusCode);
        Assert.Contains("Firma seçin.", await TextAsync(up), StringComparison.Ordinal);
        Assert.Equal(0, await CountAsync(second));
        Assert.Equal(RequestStatus.Open, (await RequestAsync(id)).Status);
    }
}
