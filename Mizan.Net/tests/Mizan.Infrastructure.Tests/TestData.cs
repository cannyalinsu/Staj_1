using System.Globalization;
using Mizan.Infrastructure.Identity;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Tests;

internal static class TestData
{
    public static readonly DateTimeOffset Now = new(2026, 12, 7, 9, 0, 0, TimeSpan.Zero);

    // Geçerli VKN üretir (TaxIdTests'teki gibi her 9 haneli gövdenin tek kontrol hanesi var).
    public static string NewVkn()
    {
        var body = Random.Shared.NextInt64(100_000_000, 999_999_999).ToString(CultureInfo.InvariantCulture);
        return Enumerable.Range(0, 10)
            .Select(d => body + (char)('0' + d))
            .Single(Mizan.Domain.TaxIds.TaxId.IsValidVkn);
    }

    public static async Task<Guid> NewUserAsync(MizanDbContext db)
    {
        var id = Guid.CreateVersion7();
        var mail = $"{id:N}@test.local";
        db.Users.Add(new AppUser { Id = id, UserName = mail, NormalizedUserName = mail.ToUpperInvariant(), Email = mail });
        await db.SaveChangesAsync(TestContext.Current.CancellationToken);
        return id;
    }
}
