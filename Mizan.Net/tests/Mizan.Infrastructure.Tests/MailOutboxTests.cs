using Microsoft.Extensions.Configuration;
using Mizan.Infrastructure.Mail;

namespace Mizan.Infrastructure.Tests;

// Aynı hesaba art arda kod istenirse e-posta bombardımanı olmasın.
public class MailOutboxTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 7, 9, 0, 0, TimeSpan.Zero);
    private static readonly OutgoingMail Mail = new("a@ornek.com", "Konu", "Metin");

    [Fact]
    public void AyniAnahtaraDakikadaBirSaatteUcGundeOn()
    {
        var outbox = new MailOutbox();

        Assert.True(outbox.TryQueue(Mail, "u1", Now));
        Assert.False(outbox.TryQueue(Mail, "u1", Now.AddSeconds(59)));
        Assert.True(outbox.TryQueue(Mail, "u2", Now.AddSeconds(59)));
        Assert.True(outbox.TryQueue(Mail, "u1", Now.AddMinutes(1)));
        Assert.True(outbox.TryQueue(Mail, "u1", Now.AddMinutes(2)));
        Assert.False(outbox.TryQueue(Mail, "u1", Now.AddMinutes(30)));      // saatte 3
        Assert.True(outbox.TryQueue(Mail, "u1", Now.AddMinutes(60)));

        var t = Now.AddMinutes(60);
        var sent = 4;
        for (var h = 1; h < 22; h++)   // ilk gönderimden sonraki 23 saat
            for (var i = 0; i < 3; i++)
                if (outbox.TryQueue(Mail, "u1", t.AddHours(h).AddMinutes(i * 2))) sent++;
        Assert.Equal(MailOutbox.PerDay, sent);                              // günde 10
        Assert.True(outbox.TryQueue(Mail, "u1", Now.AddDays(1).AddHours(2)));
    }

    [Fact]
    public async Task KlasordekiEskiEpostalarSilinir()
    {
        var folder = Path.Combine(Path.GetTempPath(), "mizan-eposta-" + Guid.NewGuid().ToString("N"));
        try
        {
            var clock = new Microsoft.Extensions.Time.Testing.FakeTimeProvider(Now);
            var config = new ConfigurationBuilder()
                .AddInMemoryCollection([new("Eposta:Klasor", folder)]).Build();
            var transport = new FolderMailTransport(config, clock);
            Directory.CreateDirectory(folder);
            var old = Path.Combine(folder, "eski.txt");
            var fresh = Path.Combine(folder, "yeni.txt");
            var other = Path.Combine(folder, "baska.log");
            foreach (var f in new[] { old, fresh, other }) await File.WriteAllTextAsync(f, "Kime: a@ornek.com", TestContext.Current.CancellationToken);
            File.SetLastWriteTimeUtc(old, (Now - FolderMailTransport.MaxAge).UtcDateTime.AddMinutes(-1));
            File.SetLastWriteTimeUtc(fresh, (Now - FolderMailTransport.MaxAge).UtcDateTime.AddMinutes(1));
            File.SetLastWriteTimeUtc(other, Now.UtcDateTime.AddDays(-30));

            await transport.SendAsync(Mail, TestContext.Current.CancellationToken);

            Assert.False(File.Exists(old));
            Assert.True(File.Exists(fresh));
            Assert.True(File.Exists(other));   // yalnız e-posta dosyaları (.txt)
            Assert.Equal(2, Directory.GetFiles(folder, "*.txt").Length);   // yeni.txt + gönderilen
        }
        finally
        {
            Directory.Delete(folder, recursive: true);
        }
    }

    private sealed class FlakyTransport : IMailTransport
    {
        public TaskCompletionSource<OutgoingMail> Delivered { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);

        public Task SendAsync(OutgoingMail mail, CancellationToken ct)
        {
            if (mail.To.Contains('(', StringComparison.Ordinal)) throw new FormatException("bozuk adres");
            Delivered.TrySetResult(mail);
            return Task.CompletedTask;
        }
    }

    [Fact]
    public async Task BozukAdresGondericiyiDurdurmaz()
    {
        var outbox = new MailOutbox();
        var transport = new FlakyTransport();
        using var sender = new MailSender(outbox, transport, Microsoft.Extensions.Logging.Abstractions.NullLogger<MailSender>.Instance);
        await sender.StartAsync(TestContext.Current.CancellationToken);

        Assert.True(outbox.TryQueue(Mail with { To = "a(b@c.com" }, "u1", Now));
        Assert.True(outbox.TryQueue(Mail, "u2", Now));

        Assert.Equal("a@ornek.com", (await transport.Delivered.Task.WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken)).To);
        await sender.StopAsync(TestContext.Current.CancellationToken);
    }
}
