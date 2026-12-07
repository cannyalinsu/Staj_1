using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;
using Npgsql;

namespace Mizan.Web.Account;

/// <summary>
/// Müşavir kaydı: hesap ve büro birlikte açılır; biri olmadan öteki kalmaz (tek işlem).
/// </summary>
internal sealed class OfficeRegistration(
    UserManager<AppUser> users, MizanDbContext db, TimeProvider clock, IdentityErrorDescriber errors)
{
    public async Task<IdentityResult> RegisterAsync(
        string displayName, string email, string password, string officeName, CancellationToken ct)
    {
        var user = new AppUser { UserName = email.Trim(), Email = email.Trim(), DisplayName = displayName.Trim() };

        try
        {
            await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
            var created = await users.CreateAsync(user, password).ConfigureAwait(false);
            if (!created.Succeeded) return created;

            db.Offices.Add(Office.Create(officeName, user.Id, clock.GetUtcNow()));
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
            await tx.CommitAsync(ct).ConfigureAwait(false);
            return created;
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Aynı e-postayla eşzamanlı iki kayıt: Identity'nin ön denetimini ikisi de geçer, veritabanı birini durdurur.
            return IdentityResult.Failed(errors.DuplicateEmail(user.Email));
        }
    }
}
