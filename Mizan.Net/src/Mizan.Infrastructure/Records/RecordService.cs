using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Records;

public sealed record RecordView(Guid Id, string Data, DateTimeOffset UpdatedAt);

/// <summary>Web formu açıkken kayıt telefondan değişti ya da silindi.</summary>
public sealed class RecordChangedException() : Domain.DomainException("Kayıt bu arada değişti ya da silindi; sayfayı yenileyip yeniden deneyin.");

/// <summary>
/// Firma yan kayıtları. Her sorgu firmanın görülebilirliğinden geçer (<see cref="CompanyAccess.VisibleTo"/>);
/// görülemeyen firma ve başka firmanın kaydı <see cref="CompanyNotFoundException"/> (404) verir.
/// Aynı kayda iki cihaz yazarsa son yazan kazanır (kayıtlar kişisel ve küçük; belge gibi onay akışı yok).
/// Dönem kilidi: kaydın kilitli döneme düşen yevmiyesini (amortisman, bordro, cari) değiştiren yazma ve silme
/// <see cref="RecordLockedException"/> verir (<see cref="RecordLock"/>); firma satırı işlem boyunca paylaşımlı kilitlenir.
/// </summary>
public sealed class RecordService(MizanDbContext db, TimeProvider clock)
{
    public async Task<IReadOnlyList<RecordView>> ListAsync(Guid userId, Guid companyId, RecordKind kind, CancellationToken ct)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        return await db.CompanyRecords.AsNoTracking()
            .Where(r => r.CompanyId == companyId && r.Kind == kind)
            .OrderBy(r => r.Id)
            .Take(CompanyRecord.MaxPerKind)
            .Select(r => new RecordView(r.Id, r.Data, r.UpdatedAt))
            .ToListAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Tek kayıt; yoksa ya da başka firmanın/türünse null.</summary>
    public async Task<RecordView?> GetAsync(Guid userId, Guid companyId, RecordKind kind, Guid id, CancellationToken ct)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        return await db.CompanyRecords.AsNoTracking()
            .Where(r => r.Id == id && r.CompanyId == companyId && r.Kind == kind)
            .Select(r => new RecordView(r.Id, r.Data, r.UpdatedAt))
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Ekler ya da değiştirir. Kimlik başka firmada ya da türde varsa 404 (taşınamaz, varlığı sızmaz).</summary>
    /// <exception cref="RecordLockedException">Değişiklik kilitli dönemin defterini değiştiriyor.</exception>
    /// <param name="expected">Web formunun açıldığı andaki <see cref="RecordView.UpdatedAt"/>; verilirse kayıt arada
    /// değiştiyse (telefondan) ya da silindiyse yazılmaz. Mobil API vermez: son yazan kazanır.</param>
    public async Task SaveAsync(Guid userId, Guid companyId, RecordKind kind, Guid id, string data, CancellationToken ct,
        DateTimeOffset? expected = null)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        // Önce kilit (kilit tarihi işlem boyunca sabit), sonra kayıt (FOR UPDATE): karşılaştırma güncel kayıtla yapılır.
        var through = await Books.PeriodGuard.HoldAsync(db, companyId, ct).ConfigureAwait(false);
        var record = await LockedRecordAsync(id, ct).ConfigureAwait(false);
        if (record is not null && (record.CompanyId != companyId || record.Kind != kind)) throw new CompanyNotFoundException();
        if (expected is { } e && (record is null || record.UpdatedAt.UtcTicks != e.UtcTicks)) throw new RecordChangedException();
        await EnsureUnlockedAsync(through, companyId, kind, id, record?.Data, data, ct).ConfigureAwait(false);
        if (record is null)
        {
            if (await db.CompanyRecords.CountAsync(r => r.CompanyId == companyId && r.Kind == kind, ct).ConfigureAwait(false) >= CompanyRecord.MaxPerKind)
                throw new Domain.DomainException($"Bu türde en çok {CompanyRecord.MaxPerKind} kayıt olabilir.");
            db.CompanyRecords.Add(CompanyRecord.Create(id, companyId, kind, data, userId, clock.GetUtcNow()));
        }
        else
        {
            record.Replace(data, userId, clock.GetUtcNow());
        }
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
            await tx.CommitAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException ex) when (ex.InnerException is Npgsql.PostgresException { SqlState: Npgsql.PostgresErrorCodes.UniqueViolation })
        {
            // Aynı yeni kaydı iki cihaz aynı anda ekledi: ikincisi tekrar denerse değiştirir.
            throw new Domain.DomainException("Kayıt aynı anda başka cihazdan eklendi; yeniden dene.");
        }
    }

    /// <summary>Siler; kayıt yoksa sessizce geçer (tekrar denenen silme).</summary>
    /// <exception cref="RecordLockedException">Kayıt kilitli dönemin defterinde.</exception>
    public async Task DeleteAsync(Guid userId, Guid companyId, RecordKind kind, Guid id, CancellationToken ct,
        DateTimeOffset? expected = null)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var through = await Books.PeriodGuard.HoldAsync(db, companyId, ct).ConfigureAwait(false);
        var record = await LockedRecordAsync(id, ct).ConfigureAwait(false);
        if (record is null || record.CompanyId != companyId || record.Kind != kind) return;
        if (expected is { } e && record.UpdatedAt.UtcTicks != e.UtcTicks) throw new RecordChangedException();
        await EnsureUnlockedAsync(through, companyId, kind, id, record.Data, null, ct).ConfigureAwait(false);
        db.CompanyRecords.Remove(record);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Kaydı işlemin sonuna dek kilitleyerek okur (aynı kayda gelen ikinci istek bekler, güncel hâli görür).</summary>
    private Task<CompanyRecord?> LockedRecordAsync(Guid id, CancellationToken ct) =>
        db.CompanyRecords.FromSql($"""SELECT * FROM "CompanyRecords" WHERE "Id" = {id} FOR UPDATE""").SingleOrDefaultAsync(ct);

    /// <summary>Değişikliğin kilitli dönemi bozmadığını denetler (firma satırı çağıranda FOR SHARE ile tutuluyor).</summary>
    private async Task EnsureUnlockedAsync(DateOnly? lockedThrough, Guid companyId, RecordKind kind, Guid id, string? before, string? after,
        CancellationToken ct)
    {
        if (lockedThrough is not { } through) return;
        var company = await db.Companies.AsNoTracking().SingleAsync(c => c.Id == companyId, ct).ConfigureAwait(false);
        if (RecordLock.Changes(company, kind, id, before, after, through)) throw new RecordLockedException(through);
    }

    private async Task EnsureVisibleAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        if (!await db.Companies.Where(CompanyAccess.VisibleTo(userId)).AnyAsync(c => c.Id == companyId, ct).ConfigureAwait(false))
            throw new CompanyNotFoundException();
    }
}
