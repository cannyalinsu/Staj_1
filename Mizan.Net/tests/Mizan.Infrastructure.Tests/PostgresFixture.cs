using Microsoft.EntityFrameworkCore;
using Mizan.Infrastructure.Persistence;
using Testcontainers.PostgreSql;

[assembly: AssemblyFixture(typeof(Mizan.Infrastructure.Tests.PostgresFixture))]

namespace Mizan.Infrastructure.Tests;

/// <summary>
/// Test çalışması başına bir kez gerçek PostgreSQL container'ı açar, sonunda siler.
/// Geliştirme veritabanına (mizan-db) dokunmaz; rastgele bir portta ayrı bir kopya kullanır.
/// </summary>
public sealed class PostgresFixture : IAsyncLifetime
{
    private readonly PostgreSqlContainer _container = new PostgreSqlBuilder("postgres:17-alpine").Build();

    public string ConnectionString => _container.GetConnectionString();

    public MizanDbContext CreateContext() =>
        new(new DbContextOptionsBuilder<MizanDbContext>().UseNpgsql(ConnectionString).Options);

    public async ValueTask InitializeAsync()
    {
        await _container.StartAsync();
        await using var db = CreateContext();
        // Şema migration'larla kurulur: yayında çalışacak SQL'in kendisi test edilir.
        await db.Database.MigrateAsync();
    }

    public ValueTask DisposeAsync() => _container.DisposeAsync();
}
