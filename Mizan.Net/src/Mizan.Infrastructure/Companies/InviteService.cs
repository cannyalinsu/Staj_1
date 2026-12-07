using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Companies;

public sealed record CreatedInvite(string Code, DateTimeOffset ExpiresAt);

/// <summary>Mükellef davetleri: müşavir kod üretir, mükellef kodla firmaya katılır.</summary>
public sealed class InviteService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Bir firmada aynı anda geçerli en çok davet (yanlışlıkla/kasıtlı yığılmaya karşı).</summary>
    public const int MaxActivePerCompany = 20;

    /// <exception cref="CompanyNotFoundException">Firma görülemiyor ya da kullanıcı müşavir değil.</exception>
    /// <exception cref="DomainException">Çok fazla geçerli davet var.</exception>
    public async Task<CreatedInvite> CreateAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        var isAdvisor = await db.Companies.VisibleWithRole(userId)
            .AnyAsync(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff), ct)
            .ConfigureAwait(false);
        if (!isAdvisor) throw new CompanyNotFoundException();

        var now = clock.GetUtcNow();
        var active = await db.CompanyInvites.CountAsync(i => i.CompanyId == companyId && i.UsedBy == null && i.ExpiresAt > now, ct)
            .ConfigureAwait(false);
        if (active >= MaxActivePerCompany)
            throw new DomainException($"Bu firmada kullanılmamış {MaxActivePerCompany} davet var; önce onlar kullanılmalı ya da süresi dolmalı.");

        var code = NewCode();
        var invite = CompanyInvite.Create(companyId, userId, Hash(code), now);
        db.CompanyInvites.Add(invite);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        return new CreatedInvite(code, invite.ExpiresAt);
    }

    /// <summary>Kullanıcıyı koddaki firmaya mükellef olarak katar; firmanın kimliğini döndürür.</summary>
    /// <exception cref="DomainException">Kod geçersiz/kullanılmış/süresi dolmuş ya da kişi zaten firmada.</exception>
    public async Task<Guid> JoinAsync(Guid userId, string code, CancellationToken ct)
    {
        var hash = Hash(CompanyInvite.Normalize(code));
        var invite = await db.CompanyInvites.SingleOrDefaultAsync(i => i.CodeHash == hash, ct).ConfigureAwait(false)
            ?? throw new DomainException(CompanyInvite.InvalidMessage);
        var company = await db.Companies.SingleAsync(c => c.Id == invite.CompanyId, ct).ConfigureAwait(false);

        invite.Use(company, userId, clock.GetUtcNow());
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateConcurrencyException)
        {
            // Aynı kodu aynı anda iki kişi kullandı: yalnız biri kazanır.
            throw new DomainException(CompanyInvite.InvalidMessage);
        }
        return company.Id;
    }

    /// <summary>Kod geçerli mi (kayıttan önce, hesap açmadan denetlemek için).</summary>
    public async Task<bool> IsUsableAsync(string code, CancellationToken ct)
    {
        var hash = Hash(CompanyInvite.Normalize(code));
        var now = clock.GetUtcNow();
        return await db.CompanyInvites.AnyAsync(i => i.CodeHash == hash && i.UsedBy == null && i.ExpiresAt > now, ct).ConfigureAwait(false);
    }

    private static string NewCode() =>
        string.Create(CompanyInvite.CodeLength, 0, (span, _) =>
        {
            for (var i = 0; i < span.Length; i++)
                span[i] = CompanyInvite.Alphabet[RandomNumberGenerator.GetInt32(CompanyInvite.Alphabet.Length)];
        });

    /// <summary>
    /// SHA-256 özeti: kod düz metin olarak saklanmaz, loglarda ve yedeklerde görünmez. Tuzsuz olduğundan
    /// sızmış bir veritabanına karşı tam koruma değildir (31^10 uzayı güçlü donanımla taranabilir);
    /// gerekirse anahtarlı özete (HMAC) geçilir. Kodun ömrü 7 gün, tek kullanımlık.
    /// </summary>
    private static string Hash(string code) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(code)));
}
