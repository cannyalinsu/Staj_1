using Microsoft.EntityFrameworkCore;

namespace Mizan.Infrastructure.Persistence;

/// <summary>
/// Veritabanı oturumu. Tablo eşlemeleri bu derlemedeki
/// <see cref="IEntityTypeConfiguration{TEntity}"/> sınıflarından okunur.
/// </summary>
public sealed class MizanDbContext(DbContextOptions<MizanDbContext> options) : DbContext(options)
{
    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        ArgumentNullException.ThrowIfNull(modelBuilder);
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(MizanDbContext).Assembly);
    }
}
