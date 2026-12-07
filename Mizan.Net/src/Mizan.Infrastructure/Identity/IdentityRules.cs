using Microsoft.AspNetCore.Identity;

namespace Mizan.Infrastructure.Identity;

/// <summary>Web paneli ve mobil API aynı hesap kurallarını kullanır (tek kaynak).</summary>
public static class IdentityRules
{
    public const int MinPasswordLength = 10;

    public static void Configure(IdentityOptions options)
    {
        ArgumentNullException.ThrowIfNull(options);
        options.User.RequireUniqueEmail = true;
        // Uzunluk karmaşıklıktan önemli (NIST 800-63B); zorunlu karakter sınıfı yok.
        options.Password.RequiredLength = MinPasswordLength;
        options.Password.RequireDigit = false;
        options.Password.RequireLowercase = false;
        options.Password.RequireUppercase = false;
        options.Password.RequireNonAlphanumeric = false;
        options.Lockout.MaxFailedAccessAttempts = 5;
        options.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(15);
        options.Lockout.AllowedForNewUsers = true;
    }
}
