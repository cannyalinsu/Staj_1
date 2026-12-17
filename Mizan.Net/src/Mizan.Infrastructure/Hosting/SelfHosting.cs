using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Hosting;

/// <summary>
/// Kendi sunucusunda (docker compose, <c>uygulama</c> profili) çalışma ayarları. Hepsi isteğe bağlı: verilmezse
/// geliştirmedeki davranış değişmez.
/// <list type="bullet">
/// <item><c>Anahtarlar:Klasor</c>: Data Protection anahtarları (oturum çerezi, antiforgery, API jetonları) bu klasörde
/// kalır; container yeniden başlayınca oturumlar düşmez.</item>
/// <item><c>Vekil:Aglar</c>: ters vekilin ağları (virgülle, ör. <c>172.28.250.0/24</c>); yalnız buradan gelen
/// X-Forwarded-For/Proto okunur (gerçek istemci IP'si hız sınırına, https bilgisi çerez ve yönlendirmeye).</item>
/// <item><c>Veritabani:OtomatikGuncelle</c>: açılışta bekleyen migration'lar uygulanır (EF Core migration kilidiyle;
/// web ve API aynı anda açılsa da bir kez).</item>
/// <item><c>Veritabani:YalnizGuncelle</c>: migration'dan sonra uygulama açılmadan çıkar (compose'daki tek seferlik
/// <c>migrate</c> servisi: tablo sahibi rolüyle bağlanır; web ve API süper olmayan uygulama rolüyle).</item>
/// </list>
/// </summary>
public static class SelfHosting
{
    public static IServiceCollection AddSelfHosting(this IServiceCollection services, IConfiguration config, string appName)
    {
        ArgumentNullException.ThrowIfNull(config);
        if (config["Anahtarlar:Klasor"] is { Length: > 0 } keys)
        {
            services.AddDataProtection()
                .SetApplicationName(appName)
                .PersistKeysToFileSystem(new DirectoryInfo(keys));
        }
        if (ProxyNetworks(config) is { Count: > 0 } networks)
        {
            services.Configure<ForwardedHeadersOptions>(o =>
            {
                o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
                o.ForwardLimit = 1;
                o.KnownProxies.Clear();
                o.KnownIPNetworks.Clear();
                foreach (var network in networks) o.KnownIPNetworks.Add(network);
            });
        }
        return services;
    }

    /// <summary>Ters vekil tanımlıysa başlıkları okur; ilk ara katman olmalı.</summary>
    public static IApplicationBuilder UseProxyHeaders(this IApplicationBuilder app, IConfiguration config) =>
        ProxyNetworks(config) is { Count: > 0 } ? app.UseForwardedHeaders() : app;

    /// <summary>Ayar açıksa bekleyen migration'ları uygular.</summary>
    public static async Task MigrateIfEnabledAsync(this IServiceProvider services, IConfiguration config, CancellationToken ct = default)
    {
        if (!config.GetValue("Veritabani:OtomatikGuncelle", false)) return;
        var scope = services.CreateAsyncScope();
        await using (scope.ConfigureAwait(false))
        {
            await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Database.MigrateAsync(ct).ConfigureAwait(false);
        }
    }

    /// <summary>Yalnız migration için mi açıldı (uygulama çalışmadan çıkmalı).</summary>
    public static bool MigrationOnly(IConfiguration config) => config.GetValue("Veritabani:YalnizGuncelle", false);

    private static List<System.Net.IPNetwork> ProxyNetworks(IConfiguration config) =>
        [.. (config["Vekil:Aglar"] ?? "")
            .Split([',', ';'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(System.Net.IPNetwork.Parse)];
}
