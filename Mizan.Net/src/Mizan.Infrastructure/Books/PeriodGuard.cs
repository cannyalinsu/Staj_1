using Microsoft.EntityFrameworkCore;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Books;

/// <summary>
/// Dönem kilidi yarışına karşı: firma satırını açık işlemin sonuna dek paylaşımlı kilitler (FOR SHARE) ve güncel kilit
/// tarihini döndürür. Kilidi değiştiren istek (UPDATE) bu işlem bitene dek bekler; bu işlem de kilidi değiştiren
/// işlem bitmeden okuyamaz. Böylece eski kilit tarihiyle kilitli döneme fiş yazılmaz ya da belge onaylanmaz.
/// Çağıran önce <c>BeginTransactionAsync</c> açmalı.
/// </summary>
internal static class PeriodGuard
{
    public static async Task<DateOnly?> HoldAsync(MizanDbContext db, Guid companyId, CancellationToken ct)
    {
        var rows = await db.Database
            .SqlQuery<DateOnly?>($"""SELECT "LockedThrough" AS "Value" FROM "Companies" WHERE "Id" = {companyId} FOR SHARE""")
            .ToListAsync(ct).ConfigureAwait(false);
        return rows.Count == 1 ? rows[0] : null;
    }

    public static bool IsLocked(DateOnly? lockedThrough, DateOnly date) => lockedThrough is { } through && date <= through;
}
