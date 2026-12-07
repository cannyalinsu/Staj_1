using System.Linq.Expressions;
using Mizan.Domain.Offices;

namespace Mizan.Domain.Companies;

/// <summary>
/// Kim hangi firmayı görür: kiracı ayrımının TEK kaynağı. Firma okuyan her sorgu buradan geçer.
/// Görülemeyen firma için uç noktalar 404 döner (varlığı sızmasın).
/// </summary>
public static class CompanyAccess
{
    /// <summary>
    /// Firmanın kendi kullanıcısı; ya da firmanın bürosunda sahip; ya da büroda çalışan ve firmaya atanmış.
    /// Büro üyeliği bitince atama kalsa bile erişim biter.
    /// </summary>
    public static Expression<Func<Company, bool>> VisibleTo(Guid userId) => c =>
        c.Members.Any(m => m.UserId == userId)
        || (c.Office != null && c.Office.Members.Any(m => m.UserId == userId
            && (m.Role == OfficeRole.Owner || c.Assignments.Any(a => a.UserId == userId))));
}
