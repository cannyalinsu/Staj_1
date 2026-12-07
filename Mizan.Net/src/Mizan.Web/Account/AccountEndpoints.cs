using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.Identity;
using Mizan.Infrastructure.Identity;

namespace Mizan.Web.Account;

public static class AccountEndpoints
{
    /// <summary>
    /// Çıkış yalnız POST ve antiforgery jetonuyla: başka bir site kimseye çıkış yaptıramaz.
    /// Form bağlamayan uç noktada ara katman jetonu kendisi reddetmez; burada açıkça doğrulanır.
    /// </summary>
    public static IEndpointRouteBuilder MapAccountEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost(AccountPaths.Logout, async Task<IResult> (HttpContext http, IAntiforgery antiforgery, SignInManager<AppUser> signIn) =>
        {
            if (!await antiforgery.IsRequestValidAsync(http).ConfigureAwait(false))
                return TypedResults.BadRequest();

            // Damga değişince bu oturumun çerezi (kopyalanmış olsa da) artık geçmez.
            var user = await signIn.UserManager.GetUserAsync(http.User).ConfigureAwait(false);
            if (user is not null) await signIn.UserManager.UpdateSecurityStampAsync(user).ConfigureAwait(false);
            await signIn.SignOutAsync().ConfigureAwait(false);
            return TypedResults.LocalRedirect(AccountPaths.Login);
        }).DisableAntiforgery();
        return app;
    }
}
