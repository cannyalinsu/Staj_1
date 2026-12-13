using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Api.Endpoints;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;
using static Mizan.Api.Tests.ApiFixture;

namespace Mizan.Api.Tests;

// Eksik belge istekleri mobilde: mükellef listeler ve notla yanıtlar; başka büro göremez.
public class RequestApiTests(ApiFixture api)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private async Task<Guid> AskAsync(string ownerEmail, Guid companyId, string title)
    {
        await using var scope = api.App.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var ownerId = await db.Users.Where(u => u.Email == ownerEmail).Select(u => u.Id).SingleAsync(Ct);
        return await scope.ServiceProvider.GetRequiredService<RequestService>()
            .CreateAsync(ownerId, companyId, title, null, new DateOnly(2026, 12, 20), Ct);
    }

    [Fact]
    public async Task MukellefListelerNotlaYanitlarBaskaBuroGoremez()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        var (member, _) = await api.NewMemberAsync(owner, companyId);
        using (member)
        {
            var id = await AskAsync(email, companyId, "Kira faturası");

            var open = Assert.Single(await GetAsync<RequestDto[]>(member, "/api/istekler?durum=open"));
            Assert.Equal((id, "Kira faturası", RequestStatus.Open, new DateOnly(2026, 12, 20)), (open.Id, open.Title, open.Status, open.Due));
            Assert.Empty(await GetAsync<RequestDto[]>(member, "/api/istekler?durum=answered"));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Get, "/api/istekler?durum=Open"));

            // Başka büronun mükellefi isteği görmez, yanıtlayamaz (404).
            var (otherEmail, otherCompany) = await api.NewOfficeAsync();
            using var otherOwner = await api.LoginClientAsync(otherEmail);
            var (otherMember, _) = await api.NewMemberAsync(otherOwner, otherCompany);
            using (otherMember)
            {
                Assert.Empty(await GetAsync<RequestDto[]>(otherMember, $"/api/istekler?firma={companyId}"));
                Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Post, $"/api/istekler/{id}/yanit",
                    new RequestAnswer(null, "yok", open.Version)));
            }

            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Post, $"/api/istekler/{id}/yanit",
                new RequestAnswer(null, " ", open.Version)));
            var answered = await PostAsync<RequestDto>(member, $"/api/istekler/{id}/yanit", new RequestAnswer(null, "Bu ay kira yok.", open.Version));
            Assert.Equal((RequestStatus.Answered, "Bu ay kira yok."), (answered.Status, answered.Reply));
            // Eski sürümle ikinci yanıt reddedilir.
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Post, $"/api/istekler/{id}/yanit",
                new RequestAnswer(null, "tekrar", open.Version)));
        }
    }

    [Fact]
    public async Task AtanmamisCalisanGoremezBaskaFirmaninBelgesiBaglanmaz()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        using var owner = await api.LoginClientAsync(email);
        var id = await AskAsync(email, companyId, "Banka ekstresi");

        using (var unassigned = await api.NewStaffAsync(email))
        {
            Assert.Empty(await GetAsync<RequestDto[]>(unassigned, "/api/istekler"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(unassigned, HttpMethod.Post, $"/api/istekler/{id}/yanit",
                new RequestAnswer(null, "yok", 0)));
        }

        // Başka büronun belgesi (taslak) yanıta bağlanamaz.
        var (otherEmail, otherCompany) = await api.NewOfficeAsync();
        Guid foreignDoc;
        await using (var scope = api.App.Services.CreateAsyncScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
            var otherOwner = await db.Users.Where(u => u.Email == otherEmail).Select(u => u.Id).SingleAsync(Ct);
            var doc = Document.Create(otherCompany, otherOwner, DocSource.Manual,
                new DocumentData(Direction.Purchase, DocType.Receipt, "Market", null, null, null, null, null, new DateOnly(2026, 11, 3),
                    [new VatLine(20, 100, 20)], 120, Payment.Cash, Category.Other), DateTimeOffset.UtcNow);
            db.Documents.Add(doc);
            await db.SaveChangesAsync(Ct);
            foreignDoc = doc.Id;
        }
        var open = Assert.Single(await GetAsync<RequestDto[]>(owner, $"/api/istekler?firma={companyId}"));
        Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(owner, HttpMethod.Post, $"/api/istekler/{id}/yanit",
            new RequestAnswer(foreignDoc, null, open.Version)));
        Assert.Equal(RequestStatus.Open, Assert.Single(await GetAsync<RequestDto[]>(owner, $"/api/istekler?firma={companyId}")).Status);
    }
}
