using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Books;

public sealed record ManualRow(Guid Id, DateOnly Date, string Description, decimal Total, int LineCount, bool Locked,
    ManualKind Kind = ManualKind.Manual);

/// <summary>Fiş, sürümü (sonraki değişiklikte verilir) ve kilitli dönemde olup olmadığı.</summary>
public sealed record ManualView(ManualEntry Entry, string CompanyName, uint Version, bool Locked);

public sealed record ManualInput(DateOnly Date, string Description, IReadOnlyList<ManualLine> Lines);

/// <summary>Firmanın dönem kilidi ve kişinin onu değiştirip değiştiremeyeceği (yalnız büro sahibi).</summary>
public sealed record PeriodLock(DateOnly? LockedThrough, bool CanChange);

/// <summary>Fiş yok ya da görülemiyor; ayırt edilmez (404).</summary>
public sealed class ManualEntryNotFoundException() : Exception("Fiş bulunamadı.");

/// <summary>
/// Elle yevmiye fişleri ve dönem kilidi. Fişleri firmanın müşavirleri (büro sahibi ve atanmış çalışan) görür ve yazar;
/// mükellef ve yabancı için firma/fiş "yok" sayılır. Kilitli döneme fiş girilmez, oradaki fiş değişmez ya da silinmez.
/// Kilidi yalnız büro sahibi koyar ve kaldırır.
/// </summary>
public sealed class JournalService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Bir firmada en çok fiş (liste ve defter bellek sınırı; belge sınırıyla aynı ölçek).</summary>
    public const int MaxPerCompany = 50_000;

    /// <summary>Yılın fişleri, tarihe göre (aynı günde eklenme sırası). Kişi müşavir değilse null.</summary>
    public async Task<IReadOnlyList<ManualRow>?> ListAsync(Guid userId, Guid companyId, int year, CancellationToken ct)
    {
        var company = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false);
        if (company is null) return null;
        var from = new DateOnly(year, 1, 1);
        var to = new DateOnly(year, 12, 31);
        var entries = await db.ManualEntries.AsNoTracking()
            .Where(e => e.CompanyId == companyId && e.Date >= from && e.Date <= to)
            .OrderBy(e => e.Date).ThenBy(e => e.CreatedAt)
            .ToListAsync(ct).ConfigureAwait(false);
        return [.. entries.Select(e => new ManualRow(e.Id, e.Date, e.Description, e.Total, e.Lines.Count, company.IsLocked(e.Date), e.Kind))];
    }

    /// <summary>Fiş; kişi firmanın müşaviri değilse null.</summary>
    public async Task<ManualView?> GetAsync(Guid userId, Guid entryId, CancellationToken ct)
    {
        var row = await db.ManualEntries.AsNoTracking()
            .Where(e => e.Id == entryId)
            .Select(e => new { Entry = e, Version = EF.Property<uint>(e, CompanyConfiguration.CompanyVersion) })
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
        if (row is null) return null;
        var company = await AdvisorCompanyAsync(userId, row.Entry.CompanyId, ct).ConfigureAwait(false);
        return company is null ? null : new ManualView(row.Entry, company.Name, row.Version, company.IsLocked(row.Entry.Date));
    }

    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">Fiş geçersiz ya da tarihi kilitli dönemde.</exception>
    public async Task<Guid> CreateAsync(Guid userId, Guid companyId, ManualInput input, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(input);
        _ = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var locked = await PeriodGuard.HoldAsync(db, companyId, ct).ConfigureAwait(false);
        EnsureOpen(locked, input.Date);
        if (await db.ManualEntries.CountAsync(e => e.CompanyId == companyId, ct).ConfigureAwait(false) >= MaxPerCompany)
            throw new DomainException($"Bu firmada {MaxPerCompany:N0} fiş var; daha fazlası eklenemez.");

        var entry = ManualEntry.Create(companyId, input.Date, input.Description, input.Lines, userId, clock.GetUtcNow());
        db.ManualEntries.Add(entry);
        await SaveAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return entry.Id;
    }

    /// <param name="version">Formun açıldığı andaki sürüm; arada değiştiyse reddedilir.</param>
    /// <returns>Yeni sürüm.</returns>
    /// <exception cref="ManualEntryNotFoundException">Fiş yok ya da kişi firmanın müşaviri değil.</exception>
    /// <exception cref="DomainException">Fiş geçersiz, eski ya da yeni tarihi kilitli dönemde, ya da arada değişti.</exception>
    public async Task<uint> UpdateAsync(Guid userId, Guid entryId, ManualInput input, uint version, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(input);
        var entry = await TrackedAsync(userId, entryId, version, ct).ConfigureAwait(false);
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var locked = await PeriodGuard.HoldAsync(db, entry.CompanyId, ct).ConfigureAwait(false);
        EnsureOpen(locked, entry.Date);
        EnsureOpen(locked, input.Date);
        entry.Update(input.Date, input.Description, input.Lines, clock.GetUtcNow());
        await SaveAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return db.Entry(entry).Property<uint>(CompanyConfiguration.CompanyVersion).CurrentValue;
    }

    /// <exception cref="ManualEntryNotFoundException">Fiş yok ya da kişi firmanın müşaviri değil.</exception>
    /// <exception cref="DomainException">Tarihi kilitli dönemde, arada değişti ya da yıl sonu fişi.</exception>
    public async Task DeleteAsync(Guid userId, Guid entryId, uint version, CancellationToken ct)
    {
        var entry = await TrackedAsync(userId, entryId, version, ct).ConfigureAwait(false);
        if (entry.Kind != ManualKind.Manual) throw ManualEntry.SystemEntry();
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        EnsureOpen(await PeriodGuard.HoldAsync(db, entry.CompanyId, ct).ConfigureAwait(false), entry.Date);
        // Bankadan gelen fiş silinince hareket yeniden işlenmeyi bekler.
        var now = clock.GetUtcNow();
        foreach (var line in await db.BankLines.Where(l => l.ManualEntryId == entry.Id).ToListAsync(ct).ConfigureAwait(false))
            line.Reopen(now);
        db.ManualEntries.Remove(entry);
        await SaveAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Firmanın dönem kilidi; kişi müşaviri değilse null.</summary>
    public async Task<PeriodLock?> LockAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        var found = await db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .Select(x => new { x.Company.LockedThrough, x.Role })
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
        return found is null ? null : new PeriodLock(found.LockedThrough, found.Role == CompanyRole.OfficeOwner);
    }

    /// <summary>
    /// Dönemi verilen ay sonuna kadar kilitler; null kilidi kaldırır. Yalnız büro sahibi. Kapatılmış yıl kilitli kalır
    /// (kilit son kapanışın 31.12'sinden geriye çekilmez): kapanıştan sonra fiş ya da belge onayı kapanışı bozmasın.
    /// </summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi görmüyor.</exception>
    /// <exception cref="DomainException">Kişi büro sahibi değil, tarih ay sonu değil ya da kapatılmış yılı açar.</exception>
    public async Task SetLockAsync(Guid userId, Guid companyId, DateOnly? through, CancellationToken ct)
    {
        var found = await db.Companies.VisibleWithRole(userId).Where(x => x.Company.Id == companyId)
            .SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (found.Role != CompanyRole.OfficeOwner) throw new DomainException("Dönem kilidini yalnız büro sahibi değiştirebilir.");
        var closed = await LastClosingAsync(db, companyId, ct).ConfigureAwait(false);
        if (closed is { } c && (through is null || through < c))
            throw new DomainException($"{c.Year} yılı kapatıldı; kilit {DateText(c)} öncesine çekilemez. Önce dönem sonu sayfasından kapanışı geri alın.");
        found.Company.LockThrough(through);
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Son kapatılan yılın kapanış günü (31.12); kapanış yoksa null.</summary>
    internal static Task<DateOnly?> LastClosingAsync(MizanDbContext db, Guid companyId, CancellationToken ct) =>
        db.ManualEntries.Where(e => e.CompanyId == companyId && (e.Kind == ManualKind.YearEnd || e.Kind == ManualKind.Closing))
            .MaxAsync(e => (DateOnly?)e.Date, ct);

    private static string DateText(DateOnly date) => date.ToString("dd.MM.yyyy", System.Globalization.CultureInfo.InvariantCulture);

    private static void EnsureOpen(DateOnly? lockedThrough, DateOnly date)
    {
        if (lockedThrough is { } through && date <= through) throw DocumentService.LockedPeriod(through);
    }

    private sealed record CompanyInfo(string Name, DateOnly? LockedThrough)
    {
        public bool IsLocked(DateOnly date) => LockedThrough is { } through && date <= through;
    }

    private Task<CompanyInfo?> AdvisorCompanyAsync(Guid userId, Guid companyId, CancellationToken ct) =>
        db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .Select(x => new CompanyInfo(x.Company.Name, x.Company.LockedThrough))
            .SingleOrDefaultAsync(ct);

    private async Task<ManualEntry> TrackedAsync(Guid userId, Guid entryId, uint version, CancellationToken ct)
    {
        var entry = await db.ManualEntries.SingleOrDefaultAsync(e => e.Id == entryId, ct).ConfigureAwait(false)
            ?? throw new ManualEntryNotFoundException();
        _ = await AdvisorCompanyAsync(userId, entry.CompanyId, ct).ConfigureAwait(false) ?? throw new ManualEntryNotFoundException();
        var stored = db.Entry(entry).Property<uint>(CompanyConfiguration.CompanyVersion);
        if (stored.CurrentValue != version) throw Changed();
        stored.OriginalValue = version;
        return entry;
    }

    private async Task SaveAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateConcurrencyException)
        {
            throw Changed();
        }
    }

    private static DomainException Changed() => new("Kayıt bu arada başka biri tarafından değiştirildi. Sayfayı yenileyip tekrar deneyin.");
}
