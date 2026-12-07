using Mizan.Domain.Companies;
using Mizan.Domain.Offices;

namespace Mizan.Infrastructure.Companies;

internal sealed class CompanyWithRole
{
    public required Company Company { get; init; }
    public required CompanyRole Role { get; init; }
}

internal static class CompanyRoles
{
    /// <summary>
    /// Görülen firmalar ve kullanıcının rolü. Rol sırası: büro sahibi, atanmış çalışan, mükellef
    /// (aynı kişi hem büroda hem firmada üye olabilir; en geniş yetki geçerli).
    /// Üyeliği bitmiş ama ataması kalan çalışan mükellefe düşer; yetki genişlemez.
    /// </summary>
    public static IQueryable<CompanyWithRole> VisibleWithRole(this IQueryable<Company> companies, Guid userId) =>
        companies.Where(CompanyAccess.VisibleTo(userId)).Select(c => new CompanyWithRole
        {
            Company = c,
            Role = c.Office != null && c.Office.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner)
                ? CompanyRole.OfficeOwner
                : c.Office != null && c.Office.Members.Any(m => m.UserId == userId) && c.Assignments.Any(a => a.UserId == userId)
                    ? CompanyRole.AssignedStaff
                    : CompanyRole.Member,
        });
}

public static class CompanyRoleExtensions
{
    /// <summary>Müşavir tarafı (büro sahibi ya da atanmış çalışan): belgeye karar verebilir.</summary>
    public static bool IsAdvisor(this CompanyRole role) => role is CompanyRole.OfficeOwner or CompanyRole.AssignedStaff;
}
