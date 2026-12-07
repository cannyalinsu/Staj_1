using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Identity;

/// <summary>
/// Kullanıcının kendi hesabını silmesi (KVKK, mağaza şartı). Şifre yeniden sorulur (yanlış denemeler hesap
/// kilidine sayılır). Üyelikler, atamalar ve oturumlar hesapla birlikte gider; eklediği belgeler firmanın
/// kaydıdır (VUK saklama yükümlülüğü), firmada kalır. Büronun tek sahibi önce büroyu devretmeli.
/// </summary>
public sealed class AccountDeletion(UserManager<AppUser> users, MizanDbContext db)
{
    /// <returns>Silindiyse null; değilse kullanıcıya gösterilecek ileti.</returns>
    public async Task<string?> DeleteAsync(Guid userId, string password, CancellationToken ct)
    {
        var user = await users.FindByIdAsync(userId.ToString()).ConfigureAwait(false);
        if (user is null) return "Hesap bulunamadı.";

        const string wrong = "Şifre yanlış. Arka arkaya 5 hatalı denemede hesap 15 dakika kilitlenir.";
        if (await users.IsLockedOutAsync(user).ConfigureAwait(false)) return wrong;
        if (!await users.CheckPasswordAsync(user, password).ConfigureAwait(false))
        {
            await users.AccessFailedAsync(user).ConfigureAwait(false);   // giriş kilidiyle aynı sayaç
            return wrong;
        }

        var soleOwner = await db.Offices.AnyAsync(o =>
            o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner)
            && o.Members.Count(m => m.Role == OfficeRole.Owner) == 1, ct).ConfigureAwait(false);
        if (soleOwner) return "Büronun tek sahibisin. Hesabını silmeden önce büroyu başka birine devret.";

        var result = await users.DeleteAsync(user).ConfigureAwait(false);
        return result.Succeeded ? null : "Hesap silinemedi. Biraz sonra tekrar dene.";
    }
}
