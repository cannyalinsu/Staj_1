using System.Security.Claims;
using Microsoft.AspNetCore.Identity;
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
                [.. rows.Select(r => new CompanyDto(r.Id, r.Name, r.TaxId, r.BookType, r.Role, r.HasCar, r.Address, r.TaxOffice, r.OfficeName))]));
        });

        api.MapPost("/davetler/katil", async (JoinRequest request, ClaimsPrincipal principal, InviteService invites, HttpContext http) =>
            TypedResults.Ok(new JoinResponse(await invites.JoinAsync(principal.UserId(), request.Code, http.RequestAborted).ConfigureAwait(false))))
            .RequireRateLimiting(AccountApi.JoinRateLimitPolicy);

        api.MapPost("/firmalar/{companyId:guid}/davet", async (Guid companyId, ClaimsPrincipal principal, InviteService invites, HttpContext http) =>
        {
            var invite = await invites.CreateAsync(principal.UserId(), companyId, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new InviteResponse(invite.Code, invite.ExpiresAt));
        });

        return api;
    }

    public static Guid UserId(this ClaimsPrincipal principal) =>
        Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)
            ?? throw new InvalidOperationException("Jetonda kullanıcı kimliği yok."), System.Globalization.CultureInfo.InvariantCulture);
}
