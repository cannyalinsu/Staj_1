using Microsoft.AspNetCore.Identity;
using Mizan.Infrastructure.Mail;

namespace Mizan.Infrastructure.Identity;

/// <summary>
/// Şifremi unuttum: e-postaya 6 haneli kod gider, kodla yeni şifre belirlenir. Kod güvenlik damgasına bağlı
/// zaman tabanlı koddur (Identity e-posta sağlayıcısı, birkaç dakika geçerli); şifre değişince damga değişir,
/// kod bir daha kullanılamaz. Yanlış kod giriş kilidiyle aynı sayaca yazılır (5 hatada 15 dakika). Olmayan
/// e-posta, kilitli hesap ve yanlış kod aynı yanıtı alır: hesabın varlığı sızmaz. Başarılı yenilemede tüm
/// cihazlardaki oturumlar kapanır.
/// </summary>
public sealed class PasswordReset(UserManager<AppUser> users, RefreshSessions sessions, MailOutbox outbox, TimeProvider clock)
{
    public const string Purpose = "SifreYenile";

    /// <summary>Yanıtlar en az bu sürede döner: hesabın var olup olmadığı süreden anlaşılmasın.</summary>
    public static readonly TimeSpan MinDuration = TimeSpan.FromMilliseconds(400);

    public const string WrongCode = "Kod hatalı ya da süresi dolmuş. Yeni kod isteyebilirsin. Arka arkaya 5 hatalı denemede hesap 15 dakika kilitlenir.";

    /// <summary>Hesap varsa ve kilitli değilse kodu kuyruğa bırakır. Sonuç her durumda aynıdır.</summary>
    public async Task RequestAsync(string email, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(email);
        var started = clock.GetTimestamp();
        await RequestCoreAsync(email).ConfigureAwait(false);
        await PadAsync(started, ct).ConfigureAwait(false);
    }

    private async Task RequestCoreAsync(string email)
    {
        var user = await users.FindByEmailAsync(email.Trim()).ConfigureAwait(false);
        if (user?.Email is null || await users.IsLockedOutAsync(user).ConfigureAwait(false)) return;

        var code = await users.GenerateUserTokenAsync(user, TokenOptions.DefaultEmailProvider, Purpose).ConfigureAwait(false);
        var body = $"""
            Merhaba {user.DisplayName},

            Mizan şifre yenileme kodun: {code}

            Kod birkaç dakika geçerlidir. Bu isteği sen yapmadıysan bu e-postayı yok say; şifren değişmez.
            Kodu kimseyle paylaşma: Mizan çalışanları kodunu asla sormaz.
            """;
        outbox.TryQueue(new OutgoingMail(user.Email, "Mizan şifre yenileme kodu", body), user.Id.ToString(), clock.GetUtcNow());
    }

    /// <summary>Kodu doğrular ve şifreyi değiştirir; başarılıysa tüm oturumlar kapanır.</summary>
    public async Task<IdentityResult> ResetAsync(string email, string code, string newPassword, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(email);
        ArgumentNullException.ThrowIfNull(code);
        var started = clock.GetTimestamp();
        var result = await ResetCoreAsync(email, code, newPassword, ct).ConfigureAwait(false);
        await PadAsync(started, ct).ConfigureAwait(false);
        return result;
    }

    private async Task PadAsync(long started, CancellationToken ct)
    {
        var left = MinDuration - clock.GetElapsedTime(started);
        if (left > TimeSpan.Zero) await Task.Delay(left, clock, ct).ConfigureAwait(false);
    }

    private async Task<IdentityResult> ResetCoreAsync(string email, string code, string newPassword, CancellationToken ct)
    {
        var wrong = IdentityResult.Failed(new IdentityError { Code = "code", Description = WrongCode });
        var user = await users.FindByEmailAsync(email.Trim()).ConfigureAwait(false);
        if (user is null || await users.IsLockedOutAsync(user).ConfigureAwait(false)) return wrong;

        if (!await users.VerifyUserTokenAsync(user, TokenOptions.DefaultEmailProvider, Purpose, code.Trim()).ConfigureAwait(false))
        {
            await users.AccessFailedAsync(user).ConfigureAwait(false);
            return wrong;
        }

        // Şifre kuralları (uzunluk) burada denetlenir; geçmezse kod hâlâ geçerlidir, kullanıcı yeniden dener.
        var token = await users.GeneratePasswordResetTokenAsync(user).ConfigureAwait(false);
        var result = await users.ResetPasswordAsync(user, token, newPassword).ConfigureAwait(false);   // güvenlik damgası değişir
        if (!result.Succeeded) return result;

        await users.ResetAccessFailedCountAsync(user).ConfigureAwait(false);
        await sessions.RevokeAllAsync(user.Id, ct).ConfigureAwait(false);
        return result;
    }
}
