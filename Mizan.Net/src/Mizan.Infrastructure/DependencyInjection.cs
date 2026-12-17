using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Hosting;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Mail;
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
        services.AddScoped<Exports.ExportService>();
        services.TryAddSingleton<IDocumentImages, DiskDocumentImages>();
        services.TryAddSingleton<ITextRecognizer, RapidTextRecognizer>();
        services.TryAddSingleton<IDocumentReader, DocumentReader>();
        services.AddScoped<InviteService>();
        services.AddScoped<Offices.OfficeService>();
        services.AddScoped<Offices.FilingService>();
        services.AddScoped<Offices.FeeService>();
        services.AddScoped<Offices.TaskService>();
        services.AddScoped<Books.BooksService>();
        services.AddScoped<Books.JournalService>();
        services.AddScoped<Books.YearEndService>();
        services.AddScoped<Books.MemberPanelService>();
        services.AddScoped<Documents.RequestService>();
        services.AddScoped<Documents.InvoiceImportService>();
        services.AddScoped<Banking.BankService>();
        services.AddScoped<Records.RecordService>();
        services.AddScoped<Identity.MemberRegistration>();
        services.AddScoped<Identity.RefreshSessions>();
        services.AddScoped<Identity.AccountDeletion>();
        services.AddScoped<Identity.PasswordReset>();
        // E-posta: Eposta:Smtp:Host verilirse SMTP. Yoksa geliştirmede klasöre yazılır; başka ortamda yalnız
        // Eposta:Klasor açıkça verilmişse (kendi sunucusu, yönetici kodu klasörden okur), değilse uygulama açılmaz
        // (kodlar sessizce diske yazılmasın, kullanıcı kodsuz kalmasın).
        services.TryAddSingleton<MailOutbox>();
        services.TryAddSingleton<IMailTransport>(sp =>
        {
            var config = sp.GetRequiredService<IConfiguration>();
            if (config["Eposta:Smtp:Host"] is { Length: > 0 })
            {
                return config["Eposta:Smtp:Gonderen"] is { Length: > 0 }
                    ? new SmtpMailTransport(config)
                    : throw new InvalidOperationException("Eposta:Smtp:Gonderen tanımlı değil.");
            }
            return sp.GetRequiredService<IHostEnvironment>().IsDevelopment() || config["Eposta:Klasor"] is { Length: > 0 }
                ? new FolderMailTransport(config, sp.GetRequiredService<TimeProvider>())
                : throw new InvalidOperationException("Eposta:Smtp:Host tanımlı değil (geliştirme dışında e-posta SMTP ile gider ya da Eposta:Klasor açıkça verilir).");
        });
        services.AddHostedService<MailSender>();
        return services;
    }
}
