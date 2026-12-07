using Microsoft.AspNetCore.Components;
using Microsoft.AspNetCore.Components.Authorization;
using Mizan.Web.Account;

namespace Mizan.Web.Components.Common;

/// <summary>Giriş isteyen statik SSR sayfaların ortak tabanı: kullanıcı kimliği ve istek iptali.</summary>
public abstract class AppPage : ComponentBase
{
    [CascadingParameter]
    private Task<AuthenticationState> AuthState { get; set; } = default!;

    [CascadingParameter]
    private HttpContext? HttpContext { get; set; }

    protected CancellationToken Aborted => HttpContext?.RequestAborted ?? CancellationToken.None;

    protected async Task<Guid> UserIdAsync() => (await AuthState).User.UserId();

    protected async Task<System.Security.Claims.ClaimsPrincipal> UserAsync() => (await AuthState).User;
}
