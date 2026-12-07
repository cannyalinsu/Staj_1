using Microsoft.EntityFrameworkCore;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Identity;

/// <summary>
/// Bir cihazdaki oturum: her yenileme jetonu bu oturumun bir sıra numarasını taşır. Yenilemede sıra bir
/// artar; eski jeton ikinci kez gelirse (çalınmış olabilir) oturum tümden iptal edilir.
/// </summary>
public sealed class RefreshSession
{
    public Guid Id { get; init; }
    public Guid UserId { get; init; }
    public int Counter { get; set; }
    public DateTimeOffset CreatedAt { get; init; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }
}

/// <summary>Yenileme jetonu dönüşümü (tek kullanımlık jeton, tekrar kullanımda oturum iptali).</summary>
public sealed class RefreshSessions(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Yenileme jetonunun ömrü; her yenilemede baştan sayılır.</summary>
    public static readonly TimeSpan Lifetime = TimeSpan.FromDays(14);

    /// <summary>Girişte yeni oturum açar; ilk jetonun sırası 0.</summary>
    public async Task<Guid> StartAsync(Guid userId, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var session = new RefreshSession { Id = Guid.CreateVersion7(now), UserId = userId, CreatedAt = now, ExpiresAt = now + Lifetime };
        db.RefreshSessions.Add(session);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        return session.Id;
    }

    /// <summary>
    /// Jetondaki sıra güncel ise sırayı ilerletir ve yenisini döndürür. Değilse null: süresi dolmuş, iptal
    /// edilmiş ya da daha önce kullanılmış jeton. Kullanılmış jeton gelirse oturum iptal edilir.
    /// Tek UPDATE ile yapılır: aynı jetonla eşzamanlı iki yenilemeden yalnız biri kazanır.
    /// </summary>
    public async Task<int?> RotateAsync(Guid sessionId, Guid userId, int counter, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var rotated = await db.RefreshSessions
            .Where(s => s.Id == sessionId && s.UserId == userId && s.Counter == counter && s.RevokedAt == null && s.ExpiresAt > now)
            .ExecuteUpdateAsync(u => u.SetProperty(s => s.Counter, s => s.Counter + 1).SetProperty(s => s.ExpiresAt, now + Lifetime), ct)
            .ConfigureAwait(false);
        if (rotated == 1) return counter + 1;

        // Eski sıra numarası: jeton ikinci kez kullanıldı. Oturumu kapat, iki taraf da yeniden girmeli.
        await db.RefreshSessions
            .Where(s => s.Id == sessionId && s.UserId == userId && s.Counter > counter && s.RevokedAt == null)
            .ExecuteUpdateAsync(u => u.SetProperty(s => s.RevokedAt, now), ct)
            .ConfigureAwait(false);
        return null;
    }

    /// <summary>Kullanıcının tüm oturumlarını kapatır (çıkış, şifre değişikliği).</summary>
    public Task RevokeAllAsync(Guid userId, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        return db.RefreshSessions.Where(s => s.UserId == userId && s.RevokedAt == null)
            .ExecuteUpdateAsync(u => u.SetProperty(s => s.RevokedAt, now), ct);
    }
}
