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
            b.UseSetting("Logging:LogLevel:Default", "Warning");
            b.UseSetting("Hesap:DakikadaFormGonderimi", formPostsPerMinute.ToString(System.Globalization.CultureInfo.InvariantCulture));
        });

    public async ValueTask DisposeAsync()
    {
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

    /// <summary>Formu GET ile açar, gizli alanları (_handler, antiforgery) alır, verilen alanlarla POST eder.</summary>
    public static async Task<HttpResponseMessage> SubmitFormAsync(
        HttpClient client, string url, IEnumerable<KeyValuePair<string, string>> fields, string? postUrl = null)
    {
        var ct = TestContext.Current.CancellationToken;
        using var page = await client.GetAsync(new Uri(url, UriKind.Relative), ct);
        page.EnsureSuccessStatusCode();
        var html = await page.Content.ReadAsStringAsync(ct);

        var form = HiddenInput().Matches(html)
            .Select(m => KeyValuePair.Create(System.Net.WebUtility.HtmlDecode(m.Groups["name"].Value),
                                             System.Net.WebUtility.HtmlDecode(m.Groups["value"].Value)))
            .Concat(fields)
            .ToList();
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
