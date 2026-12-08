using System.Security.Claims;
using Microsoft.AspNetCore.Identity;
using Mizan.Domain;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Identity;

namespace Mizan.Api.Endpoints;

public static class MeApi
{
    public static RouteGroupBuilder MapMeApi(this RouteGroupBuilder api)
    {
        api.MapGet("/ben", async (ClaimsPrincipal principal, UserManager<AppUser> users, CompanyService companies, HttpContext http) =>
        {
            var user = await users.GetUserAsync(principal).ConfigureAwait(false);
            if (user is null) return Results.Unauthorized();
            var rows = await companies.ListAsync(user.Id, null, http.RequestAborted).ConfigureAwait(false);
            return Results.Ok(new MeResponse(user.Id, user.DisplayName, user.Email ?? "",
                [.. rows.Select(r => new CompanyDto(r.Id, r.Name, r.TaxId, r.BookType, r.Role, r.HasCar, r.Address, r.TaxOffice, r.OfficeName, r.Version))]));
        });

        // Mükellef kodu firmaya, çalışan kodu büroya katar (web /katil ile aynı).
        api.MapPost("/davetler/katil", async (JoinRequest request, ClaimsPrincipal principal, InviteService invites, HttpContext http) =>
        {
            var joined = await invites.JoinAnyAsync(principal.UserId(), request.Code, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new JoinResponse(joined.Id, joined.Kind == InviteKind.Office ? "office" : "company", joined.Name));
        }).RequireRateLimiting(AccountApi.JoinRateLimitPolicy);

        // Firma ekleme: yalnız büro sahibi (CompanyService denetler). Tek bürosu varsa büro sorulmaz.
        api.MapPost("/firmalar", async (CompanyRequest request, ClaimsPrincipal principal, CompanyService companies, HttpContext http) =>
        {
            var userId = principal.UserId();
            var officeId = request.OfficeId;
            if (officeId is null)
            {
                var owned = await companies.OwnedOfficesAsync(userId, http.RequestAborted).ConfigureAwait(false);
                officeId = owned.Count switch
                {
                    0 => throw new DomainException("Firma eklemek için bir müşavir bürosunun sahibi olmalısın."),
                    1 => owned[0].Id,
                    _ => throw new DomainException("Birden çok büron var; firmayı web panelinden ekle."),
                };
            }
            var id = await companies.CreateAsync(userId, officeId.Value, Input(request), http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new CompanyCreated(id));
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        // Firma düzenleme: büro sahibi ve atanmış çalışan (VKN'yi yalnız sahip). Sürüm zorunlu: başkasının
        // arada yaptığı değişikliğin üstüne yazılmaz.
        api.MapPut("/firmalar/{companyId:guid}", async (Guid companyId, CompanyRequest request, ClaimsPrincipal principal,
            CompanyService companies, HttpContext http) =>
        {
            var version = request.Version ?? throw new DomainException("Firmanın sürümü eksik; listeyi yenileyip tekrar deneyin.");
            await companies.UpdateAsync(principal.UserId(), companyId, Input(request), version, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.NoContent();
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        // Firma silme: yalnız büro sahibi, yalnız belgesiz ve kayıtsız firma (CompanyService denetler).
        api.MapDelete("/firmalar/{companyId:guid}", async (Guid companyId, uint surum, ClaimsPrincipal principal,
            CompanyService companies, HttpContext http) =>
        {
            await companies.DeleteAsync(principal.UserId(), companyId, surum, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.NoContent();
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        api.MapPost("/firmalar/{companyId:guid}/davet", async (Guid companyId, ClaimsPrincipal principal, InviteService invites, HttpContext http) =>
        {
            var invite = await invites.CreateAsync(principal.UserId(), companyId, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new InviteResponse(invite.Code, invite.ExpiresAt));
        });

        return api;
    }

    private static CompanyInput Input(CompanyRequest r) => new(r.Name ?? "", r.TaxId ?? "", r.BookType, r.HasCar, r.Address, r.TaxOffice);

    public static Guid UserId(this ClaimsPrincipal principal) =>
        Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)
            ?? throw new InvalidOperationException("Jetonda kullanıcı kimliği yok."), System.Globalization.CultureInfo.InvariantCulture);
}
