using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Offices;

public sealed record StaffRow(Guid UserId, string DisplayName, string Email, int Companies);

public sealed record OfficeTeam(Guid Id, string Name, IReadOnlyList<StaffRow> Staff, int ActiveInvites);

/// <summary>Firmanın bürosundaki bir çalışan ve firmanın ona atanıp atanmadığı.</summary>
public sealed record CompanyStaff(Guid UserId, string DisplayName, string Email, bool Assigned);

public sealed class OfficeNotFoundException() : Exception("Büro bulunamadı.");

/// <summary>
/// Büro ekibi: çalışanları listeleme, bürodan çıkarma ve firmaya atama. Hepsi yalnız büro sahibinin işidir;
/// başkası için büro/firma "yok" sayılır (<see cref="OfficeNotFoundException"/>, <see cref="CompanyNotFoundException"/>).
/// Çalışan büroya davet koduyla katılır (<see cref="InviteService.CreateStaffAsync"/>).
/// </summary>
public sealed class OfficeService(MizanDbContext db, TimeProvider clock)
{
    private const string Conflict = "Bu kayıt az önce başka biri tarafından değiştirildi; sayfayı yenileyip tekrar deneyin.";

    /// <summary>Kişinin sahibi olduğu bürolar, çalışanları ve geçerli çalışan davet sayısıyla.</summary>
    public async Task<IReadOnlyList<OfficeTeam>> TeamsAsync(Guid userId, CancellationToken ct)
    {
        var offices = await db.Offices.AsNoTracking()
            .Where(o => o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner))
            .OrderBy(o => o.Name)
            .Select(o => new { o.Id, o.Name, Staff = o.Members.Where(m => m.Role == OfficeRole.Staff).Select(m => m.UserId).ToList() })
            .ToListAsync(ct).ConfigureAwait(false);
        if (offices.Count == 0) return [];

        var officeIds = offices.Select(o => o.Id).ToList();
        var staffIds = offices.SelectMany(o => o.Staff).Distinct().ToList();
        var users = await db.Users.AsNoTracking()
            .Where(u => staffIds.Contains(u.Id))
            .Select(u => new { u.Id, u.DisplayName, Email = u.Email ?? "" })
            .ToDictionaryAsync(u => u.Id, ct).ConfigureAwait(false);
        var assignments = await db.Companies.AsNoTracking()
            .Where(c => c.OfficeId != null && officeIds.Contains(c.OfficeId.Value))
            .SelectMany(c => c.Assignments, (c, a) => new { OfficeId = c.OfficeId!.Value, a.UserId })
            .ToListAsync(ct).ConfigureAwait(false);
        var now = clock.GetUtcNow();
        var invites = await db.StaffInvites.AsNoTracking()
            .Where(i => officeIds.Contains(i.OfficeId) && i.UsedBy == null && i.ExpiresAt > now)
            .GroupBy(i => i.OfficeId)
            .Select(g => new { g.Key, Count = g.Count() })
            .ToDictionaryAsync(g => g.Key, g => g.Count, ct).ConfigureAwait(false);

        return [.. offices.Select(o => new OfficeTeam(o.Id, o.Name,
            [.. o.Staff
                .Where(users.ContainsKey)
                .Select(id => new StaffRow(id, users[id].DisplayName, users[id].Email,
                    assignments.Count(a => a.OfficeId == o.Id && a.UserId == id)))
                .OrderBy(s => s.DisplayName, StringComparer.Create(Tr, ignoreCase: true))],
            invites.GetValueOrDefault(o.Id)))];
    }

    /// <summary>Çalışanı bürodan çıkarır; büronun firmalarındaki atamaları da kalkar.</summary>
    /// <exception cref="OfficeNotFoundException">Büro yok ya da kişi sahibi değil.</exception>
    /// <exception cref="DomainException">Çıkarılan kişi büronun çalışanı değil.</exception>
    public async Task RemoveStaffAsync(Guid ownerId, Guid officeId, Guid staffId, CancellationToken ct)
    {
        var office = await db.Offices
            .SingleOrDefaultAsync(o => o.Id == officeId && o.Members.Any(m => m.UserId == ownerId && m.Role == OfficeRole.Owner), ct)
            .ConfigureAwait(false) ?? throw new OfficeNotFoundException();
        if (office.RoleOf(staffId) != OfficeRole.Staff) throw new DomainException("Bu kişi büronun çalışanı değil.");

        var companies = await db.Companies
            .Where(c => c.OfficeId == officeId && c.Assignments.Any(a => a.UserId == staffId))
            .ToListAsync(ct).ConfigureAwait(false);
        foreach (var company in companies) company.Unassign(staffId);
        office.RemoveMember(staffId);
        await SaveWithoutInvitesAsync(staffId, db.Companies.Where(c => c.OfficeId == officeId).Select(c => c.Id), ct).ConfigureAwait(false);
    }

    /// <summary>Firmanın bürosundaki çalışanlar ve atanma durumu; kişi büro sahibi değilse null.</summary>
    public async Task<IReadOnlyList<CompanyStaff>?> CompanyStaffAsync(Guid ownerId, Guid companyId, CancellationToken ct)
    {
        var found = await OwnedAsync(ownerId, companyId, ct).ConfigureAwait(false);
        if (found is null) return null;
        var (company, office) = found.Value;

        var staffIds = office.Members.Where(m => m.Role == OfficeRole.Staff).Select(m => m.UserId).ToList();
        var users = await db.Users.AsNoTracking()
            .Where(u => staffIds.Contains(u.Id))
            .Select(u => new { u.Id, u.DisplayName, Email = u.Email ?? "" })
            .ToListAsync(ct).ConfigureAwait(false);
        return [.. users
            .Select(u => new CompanyStaff(u.Id, u.DisplayName, u.Email, company.Assignments.Any(a => a.UserId == u.Id)))
            .OrderBy(s => s.DisplayName, StringComparer.Create(Tr, ignoreCase: true))];
    }

    /// <summary>Firmayı büro çalışanına atar ya da atamayı kaldırır.</summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi firmanın büro sahibi değil.</exception>
    /// <exception cref="DomainException">Kişi büronun çalışanı değil, zaten atanmış/atanmamış ya da eşzamanlı değişiklik.</exception>
    public async Task SetAssignmentAsync(Guid ownerId, Guid companyId, Guid staffId, bool assigned, CancellationToken ct)
    {
        var (company, office) = await OwnedAsync(ownerId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (assigned)
        {
            company.AssignStaff(office, staffId);
            await SaveAsync(ct).ConfigureAwait(false);
        }
        else
        {
            company.Unassign(staffId);
            await SaveWithoutInvitesAsync(staffId, db.Companies.Where(c => c.Id == companyId).Select(c => c.Id), ct).ConfigureAwait(false);
        }
    }

    private static readonly System.Globalization.CultureInfo Tr = System.Globalization.CultureInfo.GetCultureInfo("tr-TR");

    private async Task<(Company Company, Office Office)?> OwnedAsync(Guid ownerId, Guid companyId, CancellationToken ct)
    {
        var company = await db.Companies
            .Include(c => c.Office)
            .AsSplitQuery()
            .SingleOrDefaultAsync(c => c.Id == companyId && c.Office != null
                && c.Office.Members.Any(m => m.UserId == ownerId && m.Role == OfficeRole.Owner), ct)
            .ConfigureAwait(false);
        return company?.Office is { } office ? (company, office) : null;
    }

    /// <summary>
    /// Kaydeder ve erişimi kalkan çalışanın bu firmalar için ürettiği kullanılmamış mükellef davetlerini siler
    /// (saklanan kod, erişim bittikten sonra başkasına ya da kendine dağıtılmasın). İkisi tek işlemde.
    /// </summary>
    private async Task SaveWithoutInvitesAsync(Guid staffId, IQueryable<Guid> companyIds, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        await SaveAsync(ct).ConfigureAwait(false);
        await db.CompanyInvites
            .Where(i => i.CreatedBy == staffId && i.UsedBy == null && companyIds.Contains(i.CompanyId))
            .ExecuteDeleteAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
    }

    private async Task SaveAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException)
        {
            // Firma sürümü değişti ya da aynı atama aynı anda iki kez yapıldı (birincil anahtar).
            throw new DomainException(Conflict);
        }
    }
}
