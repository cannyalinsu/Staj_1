using System.Collections.Concurrent;
using System.Globalization;
using System.Net;
using System.Net.Mail;
using System.Text;
using System.Threading.Channels;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Mizan.Infrastructure.Mail;

/// <summary>Giden e-posta (düz metin).</summary>
public sealed record OutgoingMail(string To, string Subject, string Body);

/// <summary>E-postayı gerçekten gönderen katman (SMTP ya da geliştirmede klasör).</summary>
public interface IMailTransport
{
    Task SendAsync(OutgoingMail mail, CancellationToken ct);
}

/// <summary>
/// Gönderilecek e-postalar. İstek e-postayı kuyruğa bırakıp hemen döner: yanıt süresi hesabın var olup
/// olmadığını ele vermez, SMTP yavaşlığı isteği bekletmez. Aynı anahtara (kullanıcı) art arda gönderim
/// sınırlanır (e-posta bombardımanına karşı).
/// </summary>
public sealed class MailOutbox
{
    /// <summary>Aynı anahtara iki gönderim arası en az.</summary>
    public static readonly TimeSpan MinGap = TimeSpan.FromMinutes(1);
    public const int PerHour = 3;
    public const int PerDay = 10;

    // Dolunca TryWrite false döner (DropWrite sessizce atardı ve sayaç yanlış artardı).
    private readonly Channel<OutgoingMail> _queue = Channel.CreateBounded<OutgoingMail>(
        new BoundedChannelOptions(1000) { FullMode = BoundedChannelFullMode.Wait, SingleReader = true });
    private readonly Dictionary<string, List<DateTimeOffset>> _sent = new(StringComparer.Ordinal);
    private readonly Lock _lock = new();

    public ChannelReader<OutgoingMail> Reader => _queue.Reader;

    /// <summary>
    /// Anahtara (kullanıcı) son gönderimden <see cref="MinGap"/> geçmediyse, son saatte <see cref="PerHour"/> ya da
    /// son günde <see cref="PerDay"/> gönderim olduysa göndermez. Sayaç yalnız kuyruğa giren e-postayı sayar.
    /// Sayaç süreç belleğinde: API ve web ayrı sayar (en çok iki katı).
    /// </summary>
    /// <returns>Kuyruğa girdiyse true.</returns>
    public bool TryQueue(OutgoingMail mail, string key, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(mail);
        lock (_lock)
        {
            if (_sent.Count > 10_000)
            {
                foreach (var k in _sent.Where(e => e.Value.TrueForAll(t => now - t >= TimeSpan.FromDays(1))).Select(e => e.Key).ToList())
                    _sent.Remove(k);
            }
            var times = _sent.TryGetValue(key, out var list) ? list : _sent[key] = [];
            times.RemoveAll(t => now - t >= TimeSpan.FromDays(1));
            if (times.Count >= PerDay
                || times.Count(t => now - t < TimeSpan.FromHours(1)) >= PerHour
                || times.Exists(t => now - t < MinGap)
                || !_queue.Writer.TryWrite(mail))
                return false;
            times.Add(now);
            return true;
        }
    }
}

/// <summary>Kuyruktaki e-postaları sırayla gönderir; hata günlüğe yazılır (içerik yazılmaz: kod taşıyabilir).</summary>
public sealed partial class MailSender(MailOutbox outbox, IMailTransport transport, ILogger<MailSender> log) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        // Gönderim olmasa da eski kod dosyaları açılışta temizlenir.
        if (transport is FolderMailTransport folder) folder.DeleteOld();
        await foreach (var mail in outbox.Reader.ReadAllAsync(stoppingToken).ConfigureAwait(false))
        {
            try
            {
                await transport.SendAsync(mail, stoppingToken).ConfigureAwait(false);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                // Tek bozuk adres (ör. MailAddress'in kabul etmediği) göndericiyi durdurmamalı.
                Failed(log, e.GetType().Name);
            }
        }
    }

    [LoggerMessage(Level = LogLevel.Error, Message = "E-posta gönderilemedi ({Error}).")]
    private static partial void Failed(ILogger logger, string error);
}

/// <summary>SMTP (Eposta:Smtp:Host, Port, Kullanici, Sifre, Gonderen). Bağlantı TLS ile.</summary>
public sealed class SmtpMailTransport(IConfiguration config) : IMailTransport
{
    public async Task SendAsync(OutgoingMail mail, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(mail);
        var smtp = config.GetSection("Eposta:Smtp");
        using var client = new SmtpClient(smtp["Host"], smtp.GetValue("Port", 587)) { EnableSsl = true };
        if (smtp["Kullanici"] is { Length: > 0 } user) client.Credentials = new NetworkCredential(user, smtp["Sifre"]);
        using var message = new MailMessage(smtp["Gonderen"] ?? throw new InvalidOperationException("Eposta:Smtp:Gonderen tanımlı değil."), mail.To)
        {
            Subject = mail.Subject,
            Body = mail.Body,
            BodyEncoding = Encoding.UTF8,
            SubjectEncoding = Encoding.UTF8,
        };
        await client.SendMailAsync(message, ct).ConfigureAwait(false);
    }
}

/// <summary>
/// Geliştirme ya da SMTP'siz kendi sunucusu: e-postalar klasöre metin dosyası olarak yazılır (Eposta:Klasor).
/// Dosyada alıcı adresi ve kod düz metin: her gönderimde <see cref="MaxAge"/>'den eski dosyalar silinir (hesap
/// silinince adres klasörde süresiz kalmasın; kod zaten bu süreden önce geçersiz).
/// </summary>
public sealed class FolderMailTransport(IConfiguration config, TimeProvider clock) : IMailTransport
{
    public static readonly TimeSpan MaxAge = TimeSpan.FromDays(1);

    public string Folder { get; } = config["Eposta:Klasor"] is { Length: > 0 } folder
        ? folder
        : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Mizan", "eposta");

    public async Task SendAsync(OutgoingMail mail, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(mail);
        Directory.CreateDirectory(Folder);
        var name = clock.GetUtcNow().ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture) + "-" + Guid.NewGuid().ToString("N")[..8] + ".txt";
        var text = $"Kime: {mail.To}\nKonu: {mail.Subject}\n\n{mail.Body}";
        await File.WriteAllTextAsync(Path.Combine(Folder, name), text, Encoding.UTF8, ct).ConfigureAwait(false);
        DeleteOld();
    }

    /// <summary>Eski e-posta dosyalarını siler; silinemeyen (kilitli) bir sonrakinde yeniden denenir.</summary>
    public void DeleteOld()
    {
        if (!Directory.Exists(Folder)) return;
        var cutoff = clock.GetUtcNow().UtcDateTime - MaxAge;
        foreach (var file in Directory.EnumerateFiles(Folder, "*.txt"))
        {
            try
            {
                if (File.GetLastWriteTimeUtc(file) < cutoff) File.Delete(file);
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                // Başka süreç (web/API aynı klasör) siliyor ya da açık: sonraki gönderimde yeniden.
            }
        }
    }
}
