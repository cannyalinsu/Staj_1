using Microsoft.AspNetCore.Identity;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Identity;

/// <summary>
/// Davetle kayıt: davet kodu olmadan hesap açılmaz. Hesap ve katılma tek işlemde; kod arada kullanılırsa hesap da
/// açılmamış olur. Mobil yalnız mükellef davetini kabul eder; web çalışan davetini de (<paramref name="staffToo"/>).
/// </summary>
public sealed class MemberRegistration(UserManager<AppUser> users, MizanDbContext db, InviteService invites)
{
    public async Task<IdentityResult> RegisterAsync(string displayName, string email, string password, string inviteCode,
        CancellationToken ct, bool staffToo = false)
    {
        if (!await invites.IsUsableAsync(inviteCode, ct, staffToo).ConfigureAwait(false)) return Invalid();

        var user = new AppUser { UserName = email.Trim(), Email = email.Trim(), DisplayName = Text(displayName) };
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var created = await users.CreateAsync(user, password).ConfigureAwait(false);
        if (!created.Succeeded) return created;
        try
        {
            if (staffToo) await invites.JoinAnyAsync(user.Id, inviteCode, ct).ConfigureAwait(false);
            else await invites.JoinAsync(user.Id, inviteCode, ct).ConfigureAwait(false);
        }
        catch (DomainException)
        {
            return Invalid();   // işlem geri alınır: hesap da açılmaz
        }
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return IdentityResult.Success;
    }

    private static IdentityResult Invalid() =>
        IdentityResult.Failed(new IdentityError { Code = "InvalidInvite", Description = CompanyInvite.InvalidMessage });

    private static string Text(string value)
    {
        var trimmed = value.Trim();
        if (trimmed.Length is 0 or > AppUser.DisplayNameMax)
            throw new DomainException($"Ad soyad 1-{AppUser.DisplayNameMax} karakter olmalı.");
        return trimmed;
    }
}
