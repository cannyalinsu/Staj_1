using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Identity;
using Mizan.Api.Endpoints;
using Mizan.Infrastructure;
using Mizan.Infrastructure.Hosting;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddInfrastructure();
builder.Services.AddSelfHosting(builder.Configuration, "Mizan.Api");
builder.Services.AddOpenApi();
builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<ApiErrors>();

// Enum'lar metin, camelCase: Flutter sürümündeki adlarla aynı (receipt, eInvoice, sent...).
builder.Services.ConfigureHttpJsonOptions(o => o.SerializerOptions.Converters.Add(new StrictEnumConverter()));

// İstekler küçük; yalnız görüntü yükleme ucu 2 MB'a kadar izin verir (uçtaki RequestSizeLimit).
builder.WebHost.ConfigureKestrel(k => k.Limits.MaxRequestBodySize = 1024 * 1024);

builder.Services.AddAuthentication(IdentityConstants.BearerScheme)
    .AddBearerToken(IdentityConstants.BearerScheme, o =>
    {
        o.BearerTokenExpiration = TimeSpan.FromMinutes(30);
        o.RefreshTokenExpiration = TimeSpan.FromDays(14);
    });
builder.Services.AddAuthorization();
builder.Services.AddIdentityCore<AppUser>(IdentityRules.Configure)
    .AddEntityFrameworkStores<MizanDbContext>()
    .AddSignInManager()
    .AddErrorDescriber<TurkishIdentityErrors>()
    .AddDefaultTokenProviders();   // şifre yenileme kodu (e-posta sağlayıcısı)

// Hız sınırları (hesap kilidine ek). Giriş/kayıt sıkı, yenileme gevşek: IP başına (IPv6'da /64).
// Kodla katılma kullanıcı başına: kod tahmini IP değiştirerek hızlanamaz.
var perMinute = builder.Configuration.GetValue("Hesap:DakikadaIstek", 10);
var refreshPerMinute = builder.Configuration.GetValue("Hesap:DakikadaYenileme", 60);
var joinsPerHour = builder.Configuration.GetValue("Hesap:SaatteKatilma", 10);
var recordsPerMinute = builder.Configuration.GetValue("Kayit:DakikadaYazma", 300);
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy(AccountApi.RateLimitPolicy, http => RateLimitPartition.GetFixedWindowLimiter(
        ClientKeys.ForAddress(http.Connection.RemoteIpAddress),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = perMinute, Window = TimeSpan.FromMinutes(1) }));
    o.AddPolicy(AccountApi.RefreshRateLimitPolicy, http => RateLimitPartition.GetFixedWindowLimiter(
        ClientKeys.ForAddress(http.Connection.RemoteIpAddress),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = refreshPerMinute, Window = TimeSpan.FromMinutes(1) }));
    o.AddPolicy(AccountApi.JoinRateLimitPolicy, http => RateLimitPartition.GetFixedWindowLimiter(
        http.User.FindFirstValue(ClaimTypes.NameIdentifier) ?? ClientKeys.ForAddress(http.Connection.RemoteIpAddress),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = joinsPerHour, Window = TimeSpan.FromHours(1) }));
    // Yan kayıt yazma/silme: kullanıcı başına dakikada (ilk eşitlemede telefondaki kayıtlar toplu gider).
    o.AddPolicy(RecordApi.RateLimitPolicy, http => RateLimitPartition.GetFixedWindowLimiter(
        http.User.FindFirstValue(ClaimTypes.NameIdentifier) ?? ClientKeys.ForAddress(http.Connection.RemoteIpAddress),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = recordsPerMinute, Window = TimeSpan.FromMinutes(1) }));
    // Görüntü yükleme: kullanıcı başına aynı anda en çok 2 istek (her biri belleğe 2 MB'a kadar okunur).
    o.AddPolicy(DocumentApi.ImageRateLimitPolicy, http => RateLimitPartition.GetConcurrencyLimiter(
        http.User.FindFirstValue(ClaimTypes.NameIdentifier) ?? ClientKeys.ForAddress(http.Connection.RemoteIpAddress),
        _ => new ConcurrencyLimiterOptions { PermitLimit = 2, QueueLimit = 2 }));
});

var app = builder.Build();
await app.Services.MigrateIfEnabledAsync(app.Configuration).ConfigureAwait(false);
if (SelfHosting.MigrationOnly(app.Configuration)) return;

app.UseProxyHeaders(app.Configuration);
app.UseExceptionHandler();
if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}
else
{
    app.UseHsts();
}

// Jetonlu API'de HTTP'den HTTPS'e yönlendirme yapılmaz: ilk istekteki jeton düz metin gitmiş olur.
// Geliştirme dışında düz HTTP isteği reddedilir (istemci adresi https olmalı).
if (!app.Environment.IsDevelopment())
{
    app.Use((http, next) => http.Request.IsHttps
        ? next(http)
        : Results.Problem("Yalnız HTTPS.", statusCode: StatusCodes.Status400BadRequest).ExecuteAsync(http));
}
app.UseAuthentication();
app.UseRateLimiter();   // kimlikten sonra: kodla katılma sınırı kullanıcıya göre tutulur
app.UseAuthorization();

// Ayakta mı denetimi (yük dengeleyici ve testler için); veri döndürmez.
app.MapGet("/health", () => TypedResults.Ok(new { status = "ok" }));

var api = app.MapGroup("/api");
api.MapAccountApi();

// Jetonlu uçlar: her istekte güvenlik damgası denetlenir; çıkış/şifre değişikliği jetonu hemen düşürür.
var secured = api.MapGroup("").RequireAuthorization().AddEndpointFilter(async (ctx, next) =>
{
    var signIn = ctx.HttpContext.RequestServices.GetRequiredService<SignInManager<AppUser>>();
    return await signIn.ValidateSecurityStampAsync(ctx.HttpContext.User).ConfigureAwait(false) is null
        ? TypedResults.Unauthorized()
        : await next(ctx).ConfigureAwait(false);
});
secured.MapMeApi();
secured.MapOfficeApi();
secured.MapDocumentApi();
secured.MapRecordApi();
secured.MapRequestApi();

await app.RunAsync().ConfigureAwait(false);

/// <summary>Testlerde WebApplicationFactory için görünür giriş noktası.</summary>
public partial class Program;
