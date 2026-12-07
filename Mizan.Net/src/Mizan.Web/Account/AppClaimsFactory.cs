using System.Security.Claims;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Identity;

namespace Mizan.Web.Account;

/// <summary>
/// Oturuma kişinin görünen adını (üst çubukta e-posta yerine ad) ve müşavir olup olmadığını ekler. Güvenlik damgası
/// her istekte denetlendiği için iddialar her istekte yeniden üretilir: büroya katılan/ayrılan kişi hemen görür.
/// </summary>
internal sealed class AppClaimsFactory(UserManager<AppUser> users, IOptions<IdentityOptions> options, CompanyService companies)
    : UserClaimsPrincipalFactory<AppUser>(users, options)
{
    public const string DisplayNameClaim = "mizan:ad";

    /// <summary>Bir müşavir bürosunun sahibi ya da çalışanı.</summary>
    public const string AdvisorClaim = "mizan:musavir";

    protected override async Task<ClaimsIdentity> GenerateClaimsAsync(AppUser user)
    {
        ArgumentNullException.ThrowIfNull(user);
        var identity = await base.GenerateClaimsAsync(user).ConfigureAwait(false);
        if (user.DisplayName.Length > 0) identity.AddClaim(new Claim(DisplayNameClaim, user.DisplayName));
        if (await companies.IsAdvisorAsync(user.Id, CancellationToken.None).ConfigureAwait(false))
            identity.AddClaim(new Claim(AdvisorClaim, "1"));
        return identity;
    }
}

public static class ClaimsPrincipalExtensions
{
    /// <summary>Giriş yapmış kişinin kimliği. Yetkili sayfalarda her zaman vardır.</summary>
    public static Guid UserId(this ClaimsPrincipal user) =>
        Guid.Parse(user.FindFirstValue(ClaimTypes.NameIdentifier)
            ?? throw new InvalidOperationException("Oturumda kullanıcı kimliği yok."), System.Globalization.CultureInfo.InvariantCulture);

    /// <summary>Müşavir ekranlarını görür; değilse mükellef ekranları.</summary>
    public static bool IsAdvisor(this ClaimsPrincipal user) => user.HasClaim(c => c.Type == AppClaimsFactory.AdvisorClaim);

    public static string DisplayName(this ClaimsPrincipal user) =>
        user.FindFirstValue(AppClaimsFactory.DisplayNameClaim) ?? user.Identity?.Name ?? "";
}

public static class AppPolicies
{
    /// <summary>Müşavir ekranları (onay kuyruğu, firmalar): büro sahibi ya da çalışanı.</summary>
    public const string Advisor = "musavir";
}
