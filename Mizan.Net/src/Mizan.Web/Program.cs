using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Components.Authorization;
using Microsoft.AspNetCore.Identity;
using Mizan.Infrastructure;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;
using Mizan.Web.Account;
using Mizan.Web.Components;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

builder.Services.AddInfrastructure();

// Kimlik: çerezle oturum. Giriş/kayıt sayfaları statik SSR'dir (SignInManager HttpContext ister).
builder.Services.AddCascadingAuthenticationState();
builder.Services.AddScoped<AuthenticationStateProvider, RevalidatingAuthStateProvider>();
builder.Services.AddAuthentication(options =>
{
    options.DefaultScheme = IdentityConstants.ApplicationScheme;
    options.DefaultSignInScheme = IdentityConstants.ExternalScheme;
}).AddIdentityCookies();
builder.Services.AddAuthorization();

builder.Services.AddIdentityCore<AppUser>(options =>
{
    options.User.RequireUniqueEmail = true;
    // Uzunluk karmaşıklıktan önemli (NIST 800-63B); zorunlu karakter sınıfı yok.
    options.Password.RequiredLength = 10;
    options.Password.RequireDigit = false;
    options.Password.RequireLowercase = false;
    options.Password.RequireUppercase = false;
    options.Password.RequireNonAlphanumeric = false;
    options.Lockout.MaxFailedAccessAttempts = 5;
    options.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(15);
    options.Lockout.AllowedForNewUsers = true;
})
    .AddEntityFrameworkStores<MizanDbContext>()
    .AddSignInManager()
    .AddErrorDescriber<TurkishIdentityErrors>()
    .AddDefaultTokenProviders();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<OfficeRegistration>();

builder.Services.ConfigureApplicationCookie(options =>
{
    options.Cookie.Name = "mizan.oturum";
    options.Cookie.HttpOnly = true;
    options.Cookie.SecurePolicy = CookieSecurePolicy.Always;
    options.Cookie.SameSite = SameSiteMode.Lax;
    options.LoginPath = AccountPaths.Login;
    options.LogoutPath = AccountPaths.Logout;
    options.AccessDeniedPath = AccountPaths.Login;
    options.ExpireTimeSpan = TimeSpan.FromHours(8);
    options.SlidingExpiration = true;
});

// Giriş ve kayıt formu gönderimleri IP başına sınırlı (hesap kilidine ek, parola deneme saldırısına karşı).
// Politika sayfa bileşenine bağlıdır ([EnableRateLimiting]); /giris/ gibi yol varyantları da aynı uç noktaya düşer.
// Ters vekil arkasında gerçek IP için forwarded headers yayından önce ayarlanmalı.
var formPostsPerMinute = builder.Configuration.GetValue("Hesap:DakikadaFormGonderimi", 10);
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddPolicy(AccountPaths.FormRateLimit, http =>
        HttpMethods.IsPost(http.Request.Method)
            ? RateLimitPartition.GetFixedWindowLimiter(
                http.Connection.RemoteIpAddress?.ToString() ?? "bilinmiyor",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = formPostsPerMinute, Window = TimeSpan.FromMinutes(1) })
            : RateLimitPartition.GetNoLimiter("sayfa"));
});

builder.Services.AddAntiforgery(options => options.Cookie.SecurePolicy = CookieSecurePolicy.Always);

// Çıkışta güvenlik damgası değişir; eski çerez bir sonraki istekte reddedilir.
// Her istekte bir kullanıcı sorgusu demek; müşavir paneli trafiğinde kabul edilebilir.
builder.Services.Configure<SecurityStampValidatorOptions>(options => options.ValidationInterval = TimeSpan.Zero);

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error", createScopeForErrors: true);
    app.UseHsts();
}
app.UseStatusCodePagesWithReExecute("/not-found", createScopeForStatusCodePages: true);
app.UseHttpsRedirection();

app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.UseAntiforgery();

app.MapStaticAssets();
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();
app.MapAccountEndpoints();

await app.RunAsync().ConfigureAwait(false);

/// <summary>Testlerde WebApplicationFactory için görünür giriş noktası.</summary>
public partial class Program;
