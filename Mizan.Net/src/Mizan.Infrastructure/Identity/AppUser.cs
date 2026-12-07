using Microsoft.AspNetCore.Identity;

namespace Mizan.Infrastructure.Identity;

/// <summary>
/// Giriş yapan kişi (ASP.NET Core Identity). Yetki genel rollerle değil büro/firma üyeliğiyle verilir;
/// aynı kişi bir büroda sahip, başka bir firmada mükellef olabilir.
/// </summary>
public sealed class AppUser : IdentityUser<Guid>
{
    public const int DisplayNameMax = 100;

    public string DisplayName { get; set; } = "";
}
