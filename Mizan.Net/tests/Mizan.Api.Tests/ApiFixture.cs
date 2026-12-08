using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Mizan.Api.Endpoints;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;
using Testcontainers.PostgreSql;

[assembly: AssemblyFixture(typeof(Mizan.Api.Tests.ApiFixture))]

namespace Mizan.Api.Tests;

/// <summary>Gerçek PostgreSQL container'ı + API'nin tamamı (jeton, hız sınırı, hata eşleme).</summary>
public sealed class ApiFixture : IAsyncLifetime
{
    public const string Password = "uzun-bir-sifre-1";

    /// <summary>Sunucunun kullandığı biçim: enum'lar camelCase metin.</summary>
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter(JsonNamingPolicy.CamelCase, allowIntegerValues: false) },
    };

    private readonly PostgreSqlContainer _db = new PostgreSqlBuilder("postgres:17-alpine").Build();

    public WebApplicationFactory<Program> App { get; private set; } = default!;

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public async ValueTask InitializeAsync()
    {
        await _db.StartAsync();
        App = CreateApp(accountPerMinute: 10_000);
        await using var scope = App.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<MizanDbContext>().Database.MigrateAsync();
    }

    public WebApplicationFactory<Program> CreateApp(int accountPerMinute, int joinsPerHour = 10_000) =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(b =>
        {
            b.UseSetting("ConnectionStrings:Mizan", _db.GetConnectionString());
            b.UseSetting("Dosyalar:Klasor", ImageRoot);
            b.UseSetting("Eposta:Klasor", MailRoot);
            b.UseSetting("Logging:LogLevel:Default", "Warning");
            b.UseSetting("Hesap:DakikadaIstek", accountPerMinute.ToString(System.Globalization.CultureInfo.InvariantCulture));
            b.UseSetting("Hesap:DakikadaYenileme", "10000");
            b.UseSetting("Hesap:SaatteKatilma", joinsPerHour.ToString(System.Globalization.CultureInfo.InvariantCulture));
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

    public HttpClient Client(WebApplicationFactory<Program>? app = null) =>
        (app ?? App).CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new Uri("https://localhost"), AllowAutoRedirect = false });

    public static string NewEmail() => $"t{Guid.NewGuid():N}@mizan-test.dev";

    public static string NewVkn()
    {
        var body = Random.Shared.NextInt64(100_000_000, 999_999_999).ToString(System.Globalization.CultureInfo.InvariantCulture);
        return Enumerable.Range(0, 10).Select(d => body + (char)('0' + d)).Single(Mizan.Domain.TaxIds.TaxId.IsValidVkn);
    }

    /// <summary>Büro sahibi (web'den kayıt olmuş gibi) ve bir firması. Döner: sahibin e-postası ve firma kimliği.</summary>
    public async Task<(string Email, Guid CompanyId)> NewOfficeAsync()
    {
        await using var scope = App.Services.CreateAsyncScope();
        var users = scope.ServiceProvider.GetRequiredService<UserManager<AppUser>>();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var email = NewEmail();
        var user = new AppUser { UserName = email, Email = email, DisplayName = "Ayşe Yılmaz" };
        Assert.True((await users.CreateAsync(user, Password)).Succeeded);
        var office = Office.Create("Yılmaz Müşavirlik", user.Id, DateTimeOffset.UtcNow);
        var company = Company.Create(office.Id, "Deniz Gıda", NewVkn(), BookType.Balance, DateTimeOffset.UtcNow);
        db.Offices.Add(office);
        db.Companies.Add(company);
        await db.SaveChangesAsync(Ct);
        return (email, company.Id);
    }

    public async Task<Guid> OfficeIdAsync(string ownerEmail)
    {
        await using var scope = App.Services.CreateAsyncScope();
        var owner = (await scope.ServiceProvider.GetRequiredService<UserManager<AppUser>>().FindByEmailAsync(ownerEmail))!;
        return scope.ServiceProvider.GetRequiredService<MizanDbContext>().Offices
            .Where(o => o.Members.Any(m => m.UserId == owner.Id)).Select(o => o.Id).Single();
    }

    /// <summary>Büro sahibinin bürosu için çalışan davet kodu (büro ekibi web'den yönetilir).</summary>
    public async Task<string> StaffCodeAsync(string ownerEmail)
    {
        await using var scope = App.Services.CreateAsyncScope();
        var users = scope.ServiceProvider.GetRequiredService<UserManager<AppUser>>();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        var owner = (await users.FindByEmailAsync(ownerEmail))!;
        var officeId = db.Offices.Where(o => o.Members.Any(m => m.UserId == owner.Id)).Select(o => o.Id).Single();
        var invites = scope.ServiceProvider.GetRequiredService<Mizan.Infrastructure.Companies.InviteService>();
        return (await invites.CreateStaffAsync(owner.Id, officeId, Ct)).Code;
    }

    /// <summary>Sahibin bürosuna yeni çalışan (çalışan koduyla kayıt); firmaya atanırsa [assignTo]. Jetonlu istemci.</summary>
    public async Task<HttpClient> NewStaffAsync(string ownerEmail, Guid? assignTo = null)
    {
        var email = NewEmail();
        using (var r = await Client().PostAsJsonAsync("/api/hesap/kayit",
            new RegisterRequest("Elif Kaya", email, Password, await StaffCodeAsync(ownerEmail), AcceptPrivacy: true), Json, Ct))
            Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        if (assignTo is { } companyId)
        {
            await using var scope = App.Services.CreateAsyncScope();
            var users = scope.ServiceProvider.GetRequiredService<UserManager<AppUser>>();
            var owner = (await users.FindByEmailAsync(ownerEmail))!;
            var staff = (await users.FindByEmailAsync(email))!;
            await scope.ServiceProvider.GetRequiredService<Mizan.Infrastructure.Offices.OfficeService>()
                .SetAssignmentAsync(owner.Id, companyId, staff.Id, assigned: true, Ct);
        }
        return await LoginClientAsync(email);
    }

    public static async Task<AccessTokenResponse> LoginAsync(HttpClient client, string email, string password = Password)
    {
        using var r = await client.PostAsJsonAsync("/api/hesap/giris", new LoginRequest(email, password), Json, Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<AccessTokenResponse>(Json, Ct))!;
    }

    /// <summary>Jetonu taşıyan istemci.</summary>
    public HttpClient Authed(string accessToken)
    {
        var client = Client();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return client;
    }

    public async Task<HttpClient> LoginClientAsync(string email) => Authed((await LoginAsync(Client(), email)).AccessToken);

    /// <summary>Müşavirden davet kodu alır, yeni mükellefi kaydeder; mükellefin jetonlu istemcisi.</summary>
    public async Task<(HttpClient Client, string Email)> NewMemberAsync(HttpClient advisor, Guid companyId)
    {
        var invite = await PostAsync<InviteResponse>(advisor, $"/api/firmalar/{companyId}/davet", new { });
        var email = NewEmail();
        using var r = await Client().PostAsJsonAsync("/api/hesap/kayit",
            new RegisterRequest("Mehmet Demir", email, Password, invite.Code, AcceptPrivacy: true), Json, Ct);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var token = (await r.Content.ReadFromJsonAsync<AccessTokenResponse>(Json, Ct))!;
        return (Authed(token.AccessToken), email);
    }

    public static async Task<T> GetAsync<T>(HttpClient client, string url)
    {
        using var r = await client.GetAsync(new Uri(url, UriKind.Relative), Ct);
        Assert.True(r.IsSuccessStatusCode, $"{url}: {(int)r.StatusCode} {await r.Content.ReadAsStringAsync(Ct)}");
        return (await r.Content.ReadFromJsonAsync<T>(Json, Ct))!;
    }

    public static async Task<T> PostAsync<T>(HttpClient client, string url, object body)
    {
        using var r = await client.PostAsJsonAsync(url, body, Json, Ct);
        Assert.True(r.IsSuccessStatusCode, $"{url}: {(int)r.StatusCode} {await r.Content.ReadAsStringAsync(Ct)}");
        return (await r.Content.ReadFromJsonAsync<T>(Json, Ct))!;
    }

    public static async Task<T> SendJsonAsync<T>(HttpClient client, HttpMethod method, string url, object body)
    {
        using var request = new HttpRequestMessage(method, new Uri(url, UriKind.Relative)) { Content = JsonContent.Create(body, body.GetType(), options: Json) };
        using var r = await client.SendAsync(request, Ct);
        Assert.True(r.IsSuccessStatusCode, $"{url}: {(int)r.StatusCode} {await r.Content.ReadAsStringAsync(Ct)}");
        return (await r.Content.ReadFromJsonAsync<T>(Json, Ct))!;
    }

    public static async Task<HttpStatusCode> SendAsync(HttpClient client, HttpMethod method, string url, object? body = null)
    {
        using var request = new HttpRequestMessage(method, new Uri(url, UriKind.Relative));
        if (body is not null) request.Content = JsonContent.Create(body, body.GetType(), options: Json);
        using var r = await client.SendAsync(request, Ct);
        return r.StatusCode;
    }
}
