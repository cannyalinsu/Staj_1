using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Companies;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Records;

public sealed record RecordView(Guid Id, string Data, DateTimeOffset UpdatedAt);

/// <summary>
/// Firma yan kayıtları. Her sorgu firmanın görülebilirliğinden geçer (<see cref="CompanyAccess.VisibleTo"/>);
/// görülemeyen firma ve başka firmanın kaydı <see cref="CompanyNotFoundException"/> (404) verir.
/// Aynı kayda iki cihaz yazarsa son yazan kazanır (kayıtlar kişisel ve küçük; belge gibi onay akışı yok).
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

    /// <summary>Ekler ya da değiştirir. Kimlik başka firmada ya da türde varsa 404 (taşınamaz, varlığı sızmaz).</summary>
    public async Task SaveAsync(Guid userId, Guid companyId, RecordKind kind, Guid id, string data, CancellationToken ct)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        var record = await db.CompanyRecords.SingleOrDefaultAsync(r => r.Id == id, ct).ConfigureAwait(false);
        if (record is null)
        {
            if (await db.CompanyRecords.CountAsync(r => r.CompanyId == companyId && r.Kind == kind, ct).ConfigureAwait(false) >= CompanyRecord.MaxPerKind)
                throw new Domain.DomainException($"Bu türde en çok {CompanyRecord.MaxPerKind} kayıt olabilir.");
            db.CompanyRecords.Add(CompanyRecord.Create(id, companyId, kind, data, userId, clock.GetUtcNow()));
        }
        else
        {
            if (record.CompanyId != companyId || record.Kind != kind) throw new CompanyNotFoundException();
            record.Replace(data, userId, clock.GetUtcNow());
        }
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException ex) when (ex.InnerException is Npgsql.PostgresException { SqlState: Npgsql.PostgresErrorCodes.UniqueViolation })
        {
            // Aynı yeni kaydı iki cihaz aynı anda ekledi: ikincisi tekrar denerse değiştirir.
            throw new Domain.DomainException("Kayıt aynı anda başka cihazdan eklendi; yeniden dene.");
        }
    }

    /// <summary>Siler; kayıt yoksa sessizce geçer (tekrar denenen silme).</summary>
    public async Task DeleteAsync(Guid userId, Guid companyId, RecordKind kind, Guid id, CancellationToken ct)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        await db.CompanyRecords.Where(r => r.Id == id && r.CompanyId == companyId && r.Kind == kind)
            .ExecuteDeleteAsync(ct).ConfigureAwait(false);
    }

    private async Task EnsureVisibleAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        if (!await db.Companies.Where(CompanyAccess.VisibleTo(userId)).AnyAsync(c => c.Id == companyId, ct).ConfigureAwait(false))
            throw new CompanyNotFoundException();
    }
}
