using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure;

public static class DependencyInjection
{
    /// <summary>Bağlantı dizesinin adı: ConnectionStrings:Mizan.</summary>
    public const string ConnectionName = "Mizan";

    /// <summary>
    /// Veritabanı ve altyapı servislerini kaydeder. Bağlantı dizesi ilk kullanımda okunur;
    /// böylece veritabanı gerektirmeyen uç noktalar (ör. /health) onsuz da ayağa kalkar.
    /// Şifre appsettings'e yazılmaz: geliştirmede user-secrets, sunucuda ortam değişkeni.
    /// </summary>
    public static IServiceCollection AddInfrastructure(this IServiceCollection services)
    {
        services.AddDbContext<MizanDbContext>((sp, options) =>
        {
            var connectionString = sp.GetRequiredService<IConfiguration>().GetConnectionString(ConnectionName)
                ?? throw new InvalidOperationException(
                    $"ConnectionStrings:{ConnectionName} tanımlı değil (user-secrets ya da ortam değişkeni).");
            options.UseNpgsql(connectionString);
        });
        services.TryAddSingleton(TimeProvider.System);
        services.AddScoped<CompanyService>();
        services.AddScoped<DocumentService>();
        services.TryAddSingleton<IDocumentImages, DiskDocumentImages>();
        services.AddScoped<InviteService>();
        services.AddScoped<Identity.MemberRegistration>();
        services.AddScoped<Identity.RefreshSessions>();
        services.AddScoped<Identity.AccountDeletion>();
        return services;
    }
}
