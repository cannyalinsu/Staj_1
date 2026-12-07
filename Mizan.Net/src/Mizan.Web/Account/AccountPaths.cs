namespace Mizan.Web.Account;

public static class AccountPaths
{
    public const string Login = "/giris";
    public const string Register = "/kayit";
    public const string InviteRegister = "/kayit/davetle";
    public const string Logout = "/cikis";
    public const string ForgotPassword = "/sifre-unuttum";
    public const string ResetPassword = "/sifre-yenile";

    /// <summary>Giriş/kayıt form gönderimlerinin hız sınırı politikası.</summary>
    public const string FormRateLimit = "hesap-formu";

    /// <summary>
    /// Girişten sonra dönülecek adres yalnız bu sitenin içi olabilir (açık yönlendirme engeli).
    /// "//kotu.com" ve "/\kotu.com" tarayıcıda başka siteye gider; reddedilir.
    /// </summary>
    public static string SafeReturnUrl(string? returnUrl)
    {
        if (string.IsNullOrEmpty(returnUrl)
            || returnUrl[0] != '/'
            || (returnUrl.Length > 1 && (returnUrl[1] == '/' || returnUrl[1] == '\\'))
            || returnUrl.Any(char.IsControl))
        {
            return "/";
        }
        return returnUrl;
    }
}
