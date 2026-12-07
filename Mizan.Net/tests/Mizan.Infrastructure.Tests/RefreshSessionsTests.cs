using Microsoft.Extensions.Time.Testing;
using Mizan.Infrastructure.Identity;
using static Mizan.Infrastructure.Tests.TestData;

namespace Mizan.Infrastructure.Tests;

// Yenileme jetonu dönüşümü: tek kullanımlık; kaybolan yanıta kısa pay; payın dışında tekrar kullanım oturumu kapatır.
public class RefreshSessionsTests(PostgresFixture postgres)
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task KayipYanitPayiIcindeEskiSiraKabulPayDisindaOturumKapanir()
    {
        var clock = new FakeTimeProvider(Now);
        await using var db = postgres.CreateContext();
        var user = await NewUserAsync(db);
        var sessions = new RefreshSessions(db, clock);
        var id = await sessions.StartAsync(user, Ct);

        Assert.Equal(1, await sessions.RotateAsync(id, user, 0, Ct));
        clock.Advance(TimeSpan.FromSeconds(10));
        Assert.Equal(2, await sessions.RotateAsync(id, user, 0, Ct));      // yanıt kaybolmuştu: pay içinde

        clock.Advance(RefreshSessions.Grace + TimeSpan.FromSeconds(1));
        Assert.Null(await sessions.RotateAsync(id, user, 1, Ct));          // pay dışında eski jeton
        Assert.Null(await sessions.RotateAsync(id, user, 2, Ct));          // oturum kapandı, güncel jeton da geçmez
    }

    [Fact]
    public async Task IkiDonusEskiJetonPayIcindeDeReddedilir()
    {
        var clock = new FakeTimeProvider(Now);
        await using var db = postgres.CreateContext();
        var user = await NewUserAsync(db);
        var sessions = new RefreshSessions(db, clock);
        var id = await sessions.StartAsync(user, Ct);
        await sessions.RotateAsync(id, user, 0, Ct);
        await sessions.RotateAsync(id, user, 1, Ct);

        Assert.Null(await sessions.RotateAsync(id, user, 0, Ct));
        Assert.Null(await sessions.RotateAsync(id, user, 2, Ct));
    }

    [Fact]
    public async Task BaskasininOturumuYenilenemez()
    {
        var clock = new FakeTimeProvider(Now);
        await using var db = postgres.CreateContext();
        var owner = await NewUserAsync(db);
        var other = await NewUserAsync(db);
        var sessions = new RefreshSessions(db, clock);
        var id = await sessions.StartAsync(owner, Ct);

        Assert.Null(await sessions.RotateAsync(id, other, 0, Ct));
        Assert.Equal(1, await sessions.RotateAsync(id, owner, 0, Ct));
    }
}
