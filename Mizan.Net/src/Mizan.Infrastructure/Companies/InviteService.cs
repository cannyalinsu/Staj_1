using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Offices;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Companies;

public sealed record CreatedInvite(string Code, DateTimeOffset ExpiresAt);

public enum InviteKind
{
    /// <summary>Mükellef olarak firmaya.</summary>
    Company,

    /// <summary>Çalışan olarak büroya.</summary>
    Office,
}

/// <summary>Kodla katılınan yer: firma ya da büro.</summary>
public sealed record JoinedInvite(InviteKind Kind, Guid Id, string Name);

/// <summary>
/// Davetler. Mükellef daveti: müşavir kod üretir, mükellef kodla firmaya katılır. Çalışan daveti: büro sahibi
/// kod üretir, kişi kodla büroya çalışan olarak katılır. İkisi aynı kod biçimini kullanır.
/// </summary>
public sealed class InviteService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Bir firmada aynı anda geçerli en çok davet (yanlışlıkla/kasıtlı yığılmaya karşı).</summary>
    public const int MaxActivePerCompany = 20;

    /// <summary>Bir büroda aynı anda geçerli en çok çalışan daveti.</summary>
    public const int MaxActivePerOffice = 20;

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

        // Büronun sahibi/çalışanı firmaya mükellef olarak giremez: ürettiği kodu kendisi kullanıp atamasından bağımsız,
        // bürodan çıkarılınca da süren bir erişim edinirdi. İleti geçersiz kodla aynı.
        if (company.OfficeId is { } officeId
            && await db.Offices.AnyAsync(o => o.Id == officeId && o.Members.Any(m => m.UserId == userId), ct).ConfigureAwait(false))
            throw new DomainException(CompanyInvite.InvalidMessage);

        invite.Use(company, userId, clock.GetUtcNow());
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException)
        {
            // Aynı kodu aynı anda iki kişi kullandı (sürüm) ya da kişi aynı firmanın iki kodunu aynı anda (birincil anahtar).
            throw new DomainException(CompanyInvite.InvalidMessage);
        }
        return company.Id;
    }

    /// <summary>Kod geçerli mi (kayıttan önce, hesap açmadan denetlemek için). Çalışan daveti yalnız istenirse sayılır.</summary>
    public async Task<bool> IsUsableAsync(string code, CancellationToken ct, bool staffToo = false)
    {
        var hash = Hash(CompanyInvite.Normalize(code));
        var now = clock.GetUtcNow();
        return await db.CompanyInvites.AnyAsync(i => i.CodeHash == hash && i.UsedBy == null && i.ExpiresAt > now, ct).ConfigureAwait(false)
            || (staffToo && await db.StaffInvites.AnyAsync(i => i.CodeHash == hash && i.UsedBy == null && i.ExpiresAt > now, ct).ConfigureAwait(false));
    }

    /// <summary>Büroya çalışan daveti; yalnız büro sahibi üretir.</summary>
    /// <exception cref="OfficeNotFoundException">Büro yok ya da kişi sahibi değil.</exception>
    /// <exception cref="DomainException">Çok fazla geçerli davet var.</exception>
    public async Task<CreatedInvite> CreateStaffAsync(Guid userId, Guid officeId, CancellationToken ct)
    {
        var isOwner = await db.Offices
            .AnyAsync(o => o.Id == officeId && o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner), ct)
            .ConfigureAwait(false);
        if (!isOwner) throw new OfficeNotFoundException();

        var now = clock.GetUtcNow();
        var active = await db.StaffInvites.CountAsync(i => i.OfficeId == officeId && i.UsedBy == null && i.ExpiresAt > now, ct)
            .ConfigureAwait(false);
        if (active >= MaxActivePerOffice)
            throw new DomainException($"Bu büroda kullanılmamış {MaxActivePerOffice} çalışan daveti var; önce onlar kullanılmalı ya da süresi dolmalı.");

        var code = NewCode();
        var invite = StaffInvite.Create(officeId, userId, Hash(code), now);
        db.StaffInvites.Add(invite);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        return new CreatedInvite(code, invite.ExpiresAt);
    }

    /// <summary>Kod mükellef davetiyse firmaya, çalışan davetiyse büroya katar (web: iki kod tek alandan girilir).</summary>
    /// <exception cref="DomainException">Kod geçersiz/kullanılmış/süresi dolmuş ya da kişi zaten orada.</exception>
    public async Task<JoinedInvite> JoinAnyAsync(Guid userId, string code, CancellationToken ct)
    {
        var hash = Hash(CompanyInvite.Normalize(code));
        if (await db.CompanyInvites.AnyAsync(i => i.CodeHash == hash, ct).ConfigureAwait(false))
        {
            var companyId = await JoinAsync(userId, code, ct).ConfigureAwait(false);
            var name = await db.Companies.Where(c => c.Id == companyId).Select(c => c.Name).SingleAsync(ct).ConfigureAwait(false);
            return new JoinedInvite(InviteKind.Company, companyId, name);
        }

        var invite = await db.StaffInvites.SingleOrDefaultAsync(i => i.CodeHash == hash, ct).ConfigureAwait(false)
            ?? throw new DomainException(CompanyInvite.InvalidMessage);
        var office = await db.Offices.SingleAsync(o => o.Id == invite.OfficeId, ct).ConfigureAwait(false);

        invite.Use(office, userId, clock.GetUtcNow());
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException)
        {
            // Aynı kod aynı anda iki kez (sürüm çakışması) ya da kişi aynı anda başka kodla aynı büroya (birincil anahtar).
            throw new DomainException(CompanyInvite.InvalidMessage);
        }
        return new JoinedInvite(InviteKind.Office, office.Id, office.Name);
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
