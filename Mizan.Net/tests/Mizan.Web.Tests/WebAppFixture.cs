using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Infrastructure.Persistence;
using Testcontainers.PostgreSql;

[assembly: AssemblyFixture(typeof(Mizan.Web.Tests.WebAppFixture))]

namespace Mizan.Web.Tests;

/// <summary>
/// Gerçek PostgreSQL container'ı + web uygulamasının tamamı (ara katmanlar, çerez, antiforgery).
/// Testler birbirini etkilemesin diye her test kendi e-postasıyla çalışır.
/// </summary>
public sealed partial class WebAppFixture : IAsyncLifetime
{
    private readonly PostgreSqlContainer _db = new PostgreSqlBuilder("postgres:17-alpine").Build();

    public WebApplicationFactory<Program> App { get; private set; } = default!;

    public async ValueTask InitializeAsync()
    {
        await _db.StartAsync();
        App = CreateApp(formPostsPerMinute: 10_000);
        await using var scope = App.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Database.MigrateAsync();
    }

    public WebApplicationFactory<Program> CreateApp(int formPostsPerMinute) =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(b =>
        {
            b.UseSetting("ConnectionStrings:Mizan", _db.GetConnectionString());
            b.UseSetting("Dosyalar:Klasor", ImageRoot);
            b.UseSetting("Eposta:Klasor", MailRoot);
            b.UseSetting("Logging:LogLevel:Default", "Warning");
            b.UseSetting("Hesap:DakikadaFormGonderimi", formPostsPerMinute.ToString(System.Globalization.CultureInfo.InvariantCulture));
        });

    /// <summary>Görüntüler test başına geçici klasöre yazılır.</summary>
    public string ImageRoot { get; } = Path.Combine(Path.GetTempPath(), "mizan-test-" + Guid.NewGuid().ToString("N"));

    /// <summary>Giden e-postalar (klasöre yazılır).</summary>
    public string MailRoot { get; } = Path.Combine(Path.GetTempPath(), "mizan-posta-" + Guid.NewGuid().ToString("N"));

    /// <summary>Adrese giden son şifre yenileme kodu; e-posta arka planda gider, birkaç saniye beklenir.</summary>
    public async Task<string> MailCodeAsync(string email, int count = 1)
    {
        for (var i = 0; i < 100; i++)
        {
            var mails = Directory.Exists(MailRoot)
                ? Directory.GetFiles(MailRoot).Select(File.ReadAllText).Where(t => t.StartsWith($"Kime: {email}\n", StringComparison.Ordinal)).ToList()
                : [];
            if (mails.Count >= count)
                return System.Text.RegularExpressions.Regex.Match(mails.Order(StringComparer.Ordinal).Last(), @"kodun: (\d{6})").Groups[1].Value;
            await Task.Delay(50, TestContext.Current.CancellationToken);
        }
        throw new TimeoutException($"{email} adresine e-posta gitmedi.");
    }

    public async ValueTask DisposeAsync()
    {
        if (Directory.Exists(ImageRoot)) Directory.Delete(ImageRoot, recursive: true);
        if (Directory.Exists(MailRoot)) Directory.Delete(MailRoot, recursive: true);
        if (App is not null) await App.DisposeAsync();
        await _db.DisposeAsync();
    }

    /// <summary>Çerez güvenli (Secure) olduğundan istemci https adresiyle açılır; yönlendirmeler izlenmez.</summary>
    public static HttpClient Client(WebApplicationFactory<Program> app) =>
        app.CreateClient(new WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost"),
            AllowAutoRedirect = false,
        });

    public static string NewEmail() => $"t{Guid.NewGuid():N}@mizan-test.dev";

    /// <summary>Geçerli VKN: her 9 haneli gövdenin tek kontrol hanesi var.</summary>
    public static string NewVkn()
    {
        var body = Random.Shared.NextInt64(100_000_000, 999_999_999).ToString(System.Globalization.CultureInfo.InvariantCulture);
        return Enumerable.Range(0, 10).Select(d => body + (char)('0' + d)).Single(Mizan.Domain.TaxIds.TaxId.IsValidVkn);
    }

    /// <summary>Yeni büro sahibi açar ve oturumu açık istemciyi döndürür.</summary>
    public async Task<HttpClient> NewOwnerAsync()
    {
        var client = Client(App);
        using var r = await RegisterAsync(client, NewEmail());
        Assert.Equal(System.Net.HttpStatusCode.Redirect, r.StatusCode);
        return client;
    }

    /// <summary>Formu GET ile açar, gizli alanları (_handler, antiforgery) alır, verilen alanlarla POST eder.</summary>
    public static async Task<HttpResponseMessage> SubmitFormAsync(
        HttpClient client, string url, IEnumerable<KeyValuePair<string, string>> fields, string? postUrl = null)
    {
        var ct = TestContext.Current.CancellationToken;
        using var page = await client.GetAsync(new Uri(url, UriKind.Relative), ct);
        page.EnsureSuccessStatusCode();
        var html = await page.Content.ReadAsStringAsync(ct);

        // Sayfadaki gizli alanlar; aynı adla verilen alan onları ezer (ör. başka formun _handler'ı).
        // Verilen alanlar sırasıyla eklenir: aynı ad birden çok kez olabilir (çoklu onay kutusu).
        var given = fields.ToList();
        var hidden = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (Match m in HiddenInput().Matches(html))
            hidden[System.Net.WebUtility.HtmlDecode(m.Groups["name"].Value)] = System.Net.WebUtility.HtmlDecode(m.Groups["value"].Value);
        var form = hidden.Where(h => given.All(g => g.Key != h.Key)).Concat(given).ToList();
        using var content = new FormUrlEncodedContent(form);
        return await client.PostAsync(new Uri(postUrl ?? url, UriKind.Relative), content, ct);
    }

    public static Task<HttpResponseMessage> RegisterAsync(HttpClient client, string email, string password = "uzun-bir-sifre-1") =>
        SubmitFormAsync(client, "/kayit",
        [
            new("Input.DisplayName", "Ayşe Yılmaz"),
            new("Input.OfficeName", "Yılmaz Mali Müşavirlik"),
            new("Input.Email", email),
            new("Input.Password", password),
            new("Input.ConfirmPassword", password),
            new("Input.AcceptPrivacy", "true"),
        ]);

    public static Task<HttpResponseMessage> LoginAsync(HttpClient client, string email, string password, string url = "/giris") =>
        SubmitFormAsync(client, url,
        [
            new("Input.Email", email),
            new("Input.Password", password),
        ]);

    [GeneratedRegex("""<input type="hidden" name="(?<name>[^"]+)" value="(?<value>[^"]*)""")]
    private static partial Regex HiddenInput();
}
