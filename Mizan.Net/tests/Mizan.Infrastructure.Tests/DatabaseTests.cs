using Microsoft.EntityFrameworkCore;

namespace Mizan.Infrastructure.Tests;

// Veritabanı katmanının gerçek PostgreSQL ile konuşabildiğini doğrular.
public class DatabaseTests(PostgresFixture postgres)
{
    [Fact]
    public async Task VeritabaninaBaglanir()
    {
        await using var db = postgres.CreateContext();
        Assert.True(await db.Database.CanConnectAsync(TestContext.Current.CancellationToken));
    }

    [Fact]
    public async Task Postgres17Calisir()
    {
        await using var db = postgres.CreateContext();
        var version = await db.Database
            .SqlQuery<string>($"select current_setting('server_version') as \"Value\"")
            .SingleAsync(TestContext.Current.CancellationToken);
        Assert.StartsWith("17.", version, StringComparison.Ordinal);
    }
}
