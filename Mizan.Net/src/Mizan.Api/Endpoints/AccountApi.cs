using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;
using Mizan.Infrastructure.Identity;

namespace Mizan.Api.Endpoints;

public static class AccountApi
{
    /// <summary>Giriş ve kayıt: IP (IPv6'da /64) başına sıkı sınır.</summary>
    public const string RateLimitPolicy = "hesap";

    /// <summary>Jeton yenileme: IP başına gevşek sınır (her açılışta çağrılır).</summary>
    public const string RefreshRateLimitPolicy = "yenile";

    /// <summary>Var olan kullanıcının kodla katılması: kullanıcı başına sınır (kod tahminine karşı).</summary>
    public const string JoinRateLimitPolicy = "katil";

    public const string SessionClaim = "mizan:oturum";
    public const string CounterClaim = "mizan:sira";

    private const string LoginFailed = "E-posta ya da şifre hatalı. Arka arkaya 5 hatalı denemede hesap 15 dakika kilitlenir.";

    // Olmayan e-postada da aynı süre harcansın diye şifre sahte bir özete karşı denetlenir.
    private static readonly AppUser DummyUser = new();
    private static readonly string DummyHash = new PasswordHasher<AppUser>().HashPassword(DummyUser, Guid.NewGuid().ToString());

    /// <summary>
    /// Giriş, jeton yenileme, kayıt (davet koduyla) ve çıkış. Jetonlar Identity bearer jetonudur (Data Protection
    /// ile şifreli). Her girişte bir yenileme oturumu açılır; yenileme jetonu tek kullanımlıktır. Çıkış güvenlik
    /// damgasını değiştirir ve oturumları kapatır: tüm cihazlardaki jetonlar hemen geçersiz olur.
    /// </summary>
    public static RouteGroupBuilder MapAccountApi(this RouteGroupBuilder api)
    {
        var account = api.MapGroup("/hesap");

        account.MapPost("/giris", async Task<Results<SignInHttpResult, ProblemHttpResult>> (LoginRequest request,
            UserManager<AppUser> users, SignInManager<AppUser> signIn, IPasswordHasher<AppUser> hasher, RefreshSessions sessions, HttpContext http) =>
        {
            var user = await users.FindByEmailAsync(request.Email.Trim()).ConfigureAwait(false);
            if (user is null)
            {
                hasher.VerifyHashedPassword(DummyUser, DummyHash, request.Password);
                return Failed();
            }
            // Kilitli hesap, yanlış şifre ve olmayan e-posta aynı yanıtı alır.
            var check = await signIn.CheckPasswordSignInAsync(user, request.Password, lockoutOnFailure: true).ConfigureAwait(false);
            if (!check.Succeeded) return Failed();

            var session = await sessions.StartAsync(user.Id, http.RequestAborted).ConfigureAwait(false);
            return await IssueAsync(signIn, user, session, 0).ConfigureAwait(false);
        }).RequireRateLimiting(RateLimitPolicy);

        account.MapPost("/yenile", async Task<Results<SignInHttpResult, ChallengeHttpResult>> (RefreshRequest request,
            SignInManager<AppUser> signIn, IOptionsMonitor<BearerTokenOptions> bearer, RefreshSessions sessions, TimeProvider clock, HttpContext http) =>
        {
            var ticket = bearer.Get(IdentityConstants.BearerScheme).RefreshTokenProtector.Unprotect(request.RefreshToken);
            if (ticket?.Properties.ExpiresUtc is not { } expires || clock.GetUtcNow() >= expires
                || !Guid.TryParse(ticket.Principal.FindFirstValue(SessionClaim), out var session)
                || !int.TryParse(ticket.Principal.FindFirstValue(CounterClaim), NumberStyles.None, CultureInfo.InvariantCulture, out var counter)
                || await signIn.ValidateSecurityStampAsync(ticket.Principal).ConfigureAwait(false) is not { } user)
                return TypedResults.Challenge();

            if (await sessions.RotateAsync(session, user.Id, counter, http.RequestAborted).ConfigureAwait(false) is not { } next)
                return TypedResults.Challenge();
            return await IssueAsync(signIn, user, session, next).ConfigureAwait(false);
        }).RequireRateLimiting(RefreshRateLimitPolicy);

        account.MapPost("/kayit", async Task<Results<SignInHttpResult, ValidationProblem>> (RegisterRequest request,
            MemberRegistration registration, UserManager<AppUser> users, SignInManager<AppUser> signIn, RefreshSessions sessions, HttpContext http) =>
        {
            if (!request.AcceptPrivacy)
                return TypedResults.ValidationProblem(new Dictionary<string, string[]> { ["acceptPrivacy"] = ["Aydınlatma metni onaylanmalı."] });

            var result = await registration.RegisterAsync(request.DisplayName, request.Email, request.Password, request.InviteCode, http.RequestAborted, staffToo: true)
                .ConfigureAwait(false);
            if (!result.Succeeded)
                return TypedResults.ValidationProblem(result.Errors.GroupBy(e => e.Code).ToDictionary(g => g.Key, g => g.Select(e => e.Description).ToArray()));

            var user = (await users.FindByEmailAsync(request.Email.Trim()).ConfigureAwait(false))!;
            var session = await sessions.StartAsync(user.Id, http.RequestAborted).ConfigureAwait(false);
            return await IssueAsync(signIn, user, session, 0).ConfigureAwait(false);
        }).RequireRateLimiting(RateLimitPolicy);

        // Hesap silme: şifre yeniden sorulur; giriş gibi IP başına sınırlı.
        account.MapPost("/sil", async Task<Results<NoContent, ProblemHttpResult>> (DeleteAccountRequest request, HttpContext http,
            SignInManager<AppUser> signIn, AccountDeletion deletion) =>
        {
            if (await signIn.ValidateSecurityStampAsync(http.User).ConfigureAwait(false) is not { } user)
                return TypedResults.Problem(statusCode: StatusCodes.Status401Unauthorized);
            var error = await deletion.DeleteAsync(user.Id, request.Password, http.RequestAborted).ConfigureAwait(false);
            return error is null
                ? TypedResults.NoContent()
                : TypedResults.Problem(error, statusCode: StatusCodes.Status400BadRequest, title: "Hesap silinemedi");
        }).RequireAuthorization().RequireRateLimiting(RateLimitPolicy);

        // Şifremi unuttum: yanıt hesabın varlığını ele vermez (her zaman 204; e-posta kuyruktan gider).
        account.MapPost("/sifre-unuttum", async (ForgotPasswordRequest request, PasswordReset reset, HttpContext http) =>
        {
            await reset.RequestAsync(request.Email, http.RequestAborted).ConfigureAwait(false);
            return TypedResults.NoContent();
        }).RequireRateLimiting(RateLimitPolicy);

        account.MapPost("/sifre-yenile", async Task<Results<NoContent, ValidationProblem>> (ResetPasswordRequest request,
            PasswordReset reset, HttpContext http) =>
        {
            var result = await reset.ResetAsync(request.Email, request.Code, request.NewPassword, http.RequestAborted).ConfigureAwait(false);
            return result.Succeeded
                ? TypedResults.NoContent()
                : TypedResults.ValidationProblem(result.Errors.GroupBy(e => e.Code).ToDictionary(g => g.Key, g => g.Select(e => e.Description).ToArray()));
        }).RequireRateLimiting(RateLimitPolicy);

        account.MapPost("/cikis", async (HttpContext http, UserManager<AppUser> users, RefreshSessions sessions) =>
        {
            if (await users.GetUserAsync(http.User).ConfigureAwait(false) is { } user)
            {
                await users.UpdateSecurityStampAsync(user).ConfigureAwait(false);
                await sessions.RevokeAllAsync(user.Id, http.RequestAborted).ConfigureAwait(false);
            }
            return TypedResults.NoContent();
        }).RequireAuthorization();

        return api;
    }

    private static ProblemHttpResult Failed() =>
        TypedResults.Problem(LoginFailed, statusCode: StatusCodes.Status401Unauthorized, title: "Giriş yapılamadı");

    /// <summary>Erişim ve yenileme jetonunu yazar; ikisi de oturum kimliği ve sıra numarasını taşır.</summary>
    private static async Task<SignInHttpResult> IssueAsync(SignInManager<AppUser> signIn, AppUser user, Guid session, int counter)
    {
        var principal = await signIn.CreateUserPrincipalAsync(user).ConfigureAwait(false);
        ((ClaimsIdentity)principal.Identity!).AddClaims(
        [
            new Claim(SessionClaim, session.ToString()),
            new Claim(CounterClaim, counter.ToString(CultureInfo.InvariantCulture)),
        ]);
        return TypedResults.SignIn(principal, authenticationScheme: IdentityConstants.BearerScheme);
    }
}
