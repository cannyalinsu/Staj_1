using Mizan.Web.Books;
using Mizan.Web.Documents;
using Mizan.Web.Exports;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Components.Authorization;
using Microsoft.AspNetCore.Identity;
using Mizan.Infrastructure;
using Mizan.Infrastructure.Hosting;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;
using Mizan.Web.Account;
using Mizan.Web.Components;
using Mizan.Web.Development;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

builder.Services.AddInfrastructure();
builder.Services.AddSelfHosting(builder.Configuration, "Mizan.Web");

// Kimlik: çerezle oturum. Giriş/kayıt sayfaları statik SSR'dir (SignInManager HttpContext ister).
builder.Services.AddCascadingAuthenticationState();
builder.Services.AddScoped<AuthenticationStateProvider, RevalidatingAuthStateProvider>();
builder.Services.AddAuthentication(options =>
{
    options.DefaultScheme = IdentityConstants.ApplicationScheme;
    options.DefaultSignInScheme = IdentityConstants.ExternalScheme;
}).AddIdentityCookies();
builder.Services.AddAuthorizationBuilder()
    .AddPolicy(AppPolicies.Advisor, policy => policy.RequireAuthenticatedUser().RequireClaim(AppClaimsFactory.AdvisorClaim));

builder.Services.AddIdentityCore<AppUser>(IdentityRules.Configure)
    .AddEntityFrameworkStores<MizanDbContext>()
    .AddSignInManager()
    .AddErrorDescriber<TurkishIdentityErrors>()
    .AddClaimsPrincipalFactory<AppClaimsFactory>()
    .AddDefaultTokenProviders();
builder.Services.AddScoped<OfficeRegistration>();

builder.Services.ConfigureApplicationCookie(options =>
{
    options.Cookie.Name = "mizan.oturum";
    options.Cookie.HttpOnly = true;
    options.Cookie.SecurePolicy = CookieSecurePolicy.Always;
    options.Cookie.SameSite = SameSiteMode.Lax;
    options.LoginPath = AccountPaths.Login;
    options.LogoutPath = AccountPaths.Logout;
    // Mükellef müşavir ekranını açarsa kendi masasına döner.
    options.AccessDeniedPath = "/";
    options.ExpireTimeSpan = TimeSpan.FromHours(8);
    options.SlidingExpiration = true;
});

// Giriş ve kayıt formu gönderimleri IP başına sınırlı (hesap kilidine ek, parola deneme saldırısına karşı).
// Politika sayfa bileşenine bağlıdır ([EnableRateLimiting]); /giris/ gibi yol varyantları da aynı uç noktaya düşer.
// Ters vekil arkasında gerçek IP: Vekil:Aglar (SelfHosting).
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
    // Belge yükleme ve kaydetme: kullanıcı başına (aynı büroda NAT arkasındaki mükellefler birbirini kısmasın).
    var uploadsPerMinute = builder.Configuration.GetValue("Belge:DakikadaYukleme", 30);
    options.AddPolicy(UploadLimits.RateLimitPolicy, http =>
        HttpMethods.IsPost(http.Request.Method)
            ? RateLimitPartition.GetFixedWindowLimiter(
                http.User.Identity?.IsAuthenticated == true ? "u:" + http.User.UserId() : "ip:" + http.Connection.RemoteIpAddress,
                _ => new FixedWindowRateLimiterOptions { PermitLimit = uploadsPerMinute, Window = TimeSpan.FromMinutes(1) })
            : RateLimitPartition.GetNoLimiter("sayfa"));
    var bulkPerMinute = builder.Configuration.GetValue("Belge:DakikadaTopluYukleme", 3);
    options.AddPolicy(UploadLimits.BulkRateLimitPolicy, http =>
        HttpMethods.IsPost(http.Request.Method)
            ? RateLimitPartition.GetFixedWindowLimiter(
                http.User.Identity?.IsAuthenticated == true ? "u:" + http.User.UserId() : "ip:" + http.Connection.RemoteIpAddress,
                _ => new FixedWindowRateLimiterOptions { PermitLimit = bulkPerMinute, Window = TimeSpan.FromMinutes(1) })
            : RateLimitPartition.GetNoLimiter("sayfa"));
    // Aktarım dosyası üretmek veritabanı ve bellek ister: kullanıcı başına dakikada sınırlı.
    var exportsPerMinute = builder.Configuration.GetValue("Aktarim:DakikadaIndirme", 20);
    options.AddPolicy(Mizan.Web.Exports.ExportEndpoints.RateLimitPolicy, http =>
        RateLimitPartition.GetFixedWindowLimiter(
            "u:" + http.User.UserId(),
            _ => new FixedWindowRateLimiterOptions { PermitLimit = exportsPerMinute, Window = TimeSpan.FromMinutes(1) }));
});

builder.Services.AddAntiforgery(options => options.Cookie.SecurePolicy = CookieSecurePolicy.Always);

// Çıkışta güvenlik damgası değişir; eski çerez bir sonraki istekte reddedilir.
// Her istekte bir kullanıcı sorgusu demek; müşavir paneli trafiğinde kabul edilebilir.
builder.Services.Configure<SecurityStampValidatorOptions>(options => options.ValidationInterval = TimeSpan.Zero);

var app = builder.Build();
await app.Services.MigrateIfEnabledAsync(app.Configuration).ConfigureAwait(false);
if (SelfHosting.MigrationOnly(app.Configuration)) return;

app.UseProxyHeaders(app.Configuration);
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error", createScopeForErrors: true);
    app.UseHsts();
}
app.UseStatusCodePagesWithReExecute("/not-found", createScopeForStatusCodePages: true);
app.UseHttpsRedirection();

app.UseAuthentication();
app.UseAuthorization();
app.UseRateLimiter();   // kimlikten sonra: yükleme sınırı kullanıcı başına
app.UseAntiforgery();

app.MapStaticAssets();
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();
app.MapAccountEndpoints();
app.MapDocumentImages();
app.MapExports();
app.MapBookReports();
if (app.Environment.IsDevelopment()) app.MapDemoDocuments();

await app.RunAsync().ConfigureAwait(false);

/// <summary>Testlerde WebApplicationFactory için görünür giriş noktası.</summary>
public partial class Program;
