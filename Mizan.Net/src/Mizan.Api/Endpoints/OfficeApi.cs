using System.Security.Claims;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Offices;

namespace Mizan.Api.Endpoints;

/// <summary>
/// Büro ekibi (web /buro ile aynı işler): çalışan davet kodu, bürodan çıkarma, firmaya atama. Hepsi yalnız büro
/// sahibinin; başkası için büro/firma yok sayılır (404, <see cref="OfficeService"/> denetler).
/// </summary>
public static class OfficeApi
{
    public static RouteGroupBuilder MapOfficeApi(this RouteGroupBuilder api)
    {
        // Sahibi olunan bürolar; sahip değilse boş liste.
        api.MapGet("/burolar", async (ClaimsPrincipal principal, OfficeService offices, HttpContext http) =>
        {
            var teams = await offices.TeamsAsync(principal.UserId(), http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(teams.Select(t => new OfficeDto(t.Id, t.Name,
                [.. t.Staff.Select(s => new StaffDto(s.UserId, s.DisplayName, s.Email, s.Companies))], t.ActiveInvites)).ToList());
        });

        api.MapPost("/burolar/{officeId:guid}/davet", async (Guid officeId, ClaimsPrincipal principal, InviteService invites, HttpContext http) =>
        {
            var invite = await invites.CreateStaffAsync(principal.UserId(), officeId, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.Ok(new InviteResponse(invite.Code, invite.ExpiresAt));
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        api.MapDelete("/burolar/{officeId:guid}/calisanlar/{staffId:guid}", async (Guid officeId, Guid staffId, ClaimsPrincipal principal,
            OfficeService offices, HttpContext http) =>
        {
            await offices.RemoveStaffAsync(principal.UserId(), officeId, staffId, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.NoContent();
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        api.MapGet("/firmalar/{companyId:guid}/calisanlar", async (Guid companyId, ClaimsPrincipal principal, OfficeService offices, HttpContext http) =>
        {
            var staff = await offices.CompanyStaffAsync(principal.UserId(), companyId, http.RequestAborted).ConfigureAwait(false)
                ?? throw new CompanyNotFoundException();
            return TypedResults.Ok(staff.Select(s => new CompanyStaffDto(s.UserId, s.DisplayName, s.Email, s.Assigned)).ToList());
        });

        api.MapPut("/firmalar/{companyId:guid}/calisanlar/{staffId:guid}", async (Guid companyId, Guid staffId, AssignRequest request,
            ClaimsPrincipal principal, OfficeService offices, HttpContext http) =>
        {
            await offices.SetAssignmentAsync(principal.UserId(), companyId, staffId, request.Assigned, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.NoContent();
        }).RequireRateLimiting(RecordApi.RateLimitPolicy);

        return api;
    }
}
