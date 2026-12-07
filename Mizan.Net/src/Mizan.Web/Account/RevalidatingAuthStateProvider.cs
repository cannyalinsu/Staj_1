using System.Security.Claims;
using Microsoft.AspNetCore.Components.Authorization;
using Microsoft.AspNetCore.Components.Server;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;
using Mizan.Infrastructure.Identity;

namespace Mizan.Web.Account;

/// <summary>
/// Açık etkileşimli bağlantıda (SignalR devresi) oturumu 30 dakikada bir yeniden denetler.
/// Şifre değişir ya da hesap silinirse güvenlik damgası değişir; açık sekme de oturumu kaybeder.
/// </summary>
internal sealed class RevalidatingAuthStateProvider(
    ILoggerFactory loggerFactory,
    IServiceScopeFactory scopeFactory,
    IOptions<IdentityOptions> options)
    : RevalidatingServerAuthenticationStateProvider(loggerFactory)
{
    protected override TimeSpan RevalidationInterval => TimeSpan.FromMinutes(30);

    protected override async Task<bool> ValidateAuthenticationStateAsync(
        AuthenticationState authenticationState, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var users = scope.ServiceProvider.GetRequiredService<UserManager<AppUser>>();
        return await IsStampValidAsync(users, authenticationState.User).ConfigureAwait(false);
    }

    private async Task<bool> IsStampValidAsync(UserManager<AppUser> users, ClaimsPrincipal principal)
    {
        var user = await users.GetUserAsync(principal).ConfigureAwait(false);
        if (user is null) return false;
        if (!users.SupportsUserSecurityStamp) return true;
        var claimStamp = principal.FindFirstValue(options.Value.ClaimsIdentity.SecurityStampClaimType);
        var userStamp = await users.GetSecurityStampAsync(user).ConfigureAwait(false);
        return claimStamp == userStamp;
    }
}
