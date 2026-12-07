using Mizan.Domain.Companies;
using Mizan.Infrastructure.Companies;

namespace Mizan.Web.Components.Common;

public static class Labels
{
    public static string Of(BookType type) => type switch
    {
        BookType.Balance => "Bilanço esası",
        BookType.Business => "İşletme hesabı",
        BookType.Freelance => "Serbest meslek",
        _ => type.ToString(),
    };

    public static string Of(CompanyRole role) => role switch
    {
        CompanyRole.OfficeOwner => "Büro sahibi",
        CompanyRole.AssignedStaff => "Atanmış çalışan",
        CompanyRole.Member => "Mükellef",
        _ => role.ToString(),
    };
}
