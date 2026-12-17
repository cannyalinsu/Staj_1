using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;
using Npgsql;

namespace Mizan.Infrastructure.Offices;

public sealed record FeeRow(Guid CompanyId, string CompanyName, decimal? MonthlyFee, DateOnly? Since, decimal Charged, decimal Paid,
    DateOnly? LastPayment)
{
    public decimal Balance => Charged - Paid;
}

public sealed record FeeAccount(Guid CompanyId, string CompanyName, decimal? MonthlyFee, DateOnly? Since, IReadOnlyList<FeeEntry> Entries,
    decimal Balance, bool Truncated);

/// <summary>
/// Müşavirlik ücreti takibi: firma başına aylık ücret, aylık tahakkuk, tahsilat ve bakiye. Yalnız büro sahibi
/// (çalışan ve mükellef için firma "yok": <see cref="CompanyNotFoundException"/>). Para decimal, 2 basamak.
/// </summary>
public sealed class FeeService(MizanDbContext db, TimeProvider clock)
{
    public const int MaxCompanies = 500;
    public const int MaxEntries = 1000;

    private IQueryable<Company> Owned(Guid userId) =>
        db.Companies.VisibleWithRole(userId).Where(x => x.Role == CompanyRole.OfficeOwner).Select(x => x.Company);

    /// <summary>Sahibi olunan bütün firmalar (ücreti olmayanlar da), ada göre.</summary>
    public async Task<IReadOnlyList<FeeRow>> OverviewAsync(Guid userId, CancellationToken ct)
    {
        var companies = await Owned(userId).AsNoTracking()
            .OrderBy(c => c.Name).ThenBy(c => c.Id)
            .Select(c => new { c.Id, c.Name })
            .Take(MaxCompanies)
            .ToListAsync(ct).ConfigureAwait(false);
        var ids = companies.Select(c => c.Id).ToList();
        var plans = await db.ClientFees.AsNoTracking().Where(f => ids.Contains(f.CompanyId))
            .ToDictionaryAsync(f => f.CompanyId, ct).ConfigureAwait(false);
        var sums = await db.FeeEntries.AsNoTracking().Where(e => ids.Contains(e.CompanyId))
            .GroupBy(e => e.CompanyId)
            .Select(g => new
            {
                g.Key,
                Charged = g.Where(e => e.Kind == FeeKind.Charge).Sum(e => e.Amount),
                Paid = g.Where(e => e.Kind == FeeKind.Payment).Sum(e => e.Amount),
                Last = g.Where(e => e.Kind == FeeKind.Payment).Max(e => (DateOnly?)e.Date),
            })
            .ToDictionaryAsync(g => g.Key, ct).ConfigureAwait(false);
        return [.. companies.Select(c =>
        {
            var plan = plans.GetValueOrDefault(c.Id);
            var sum = sums.GetValueOrDefault(c.Id);
            return new FeeRow(c.Id, c.Name, plan?.Amount, plan?.Since, sum?.Charged ?? 0, sum?.Paid ?? 0, sum?.Last);
        })];
    }

    /// <summary>Firmanın ücret hesabı (son hareketler önce); başkasının firmasında null.</summary>
    public async Task<FeeAccount?> AccountAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        var company = await Owned(userId).AsNoTracking().Where(c => c.Id == companyId).Select(c => new { c.Id, c.Name })
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
        if (company is null) return null;
        var plan = await db.ClientFees.AsNoTracking().SingleOrDefaultAsync(f => f.CompanyId == companyId, ct).ConfigureAwait(false);
        var entries = await db.FeeEntries.AsNoTracking().Where(e => e.CompanyId == companyId)
            .OrderByDescending(e => e.Date).ThenByDescending(e => e.CreatedAt)
            .Take(MaxEntries + 1)
            .ToListAsync(ct).ConfigureAwait(false);
        var balance = await db.FeeEntries.AsNoTracking().Where(e => e.CompanyId == companyId)
            .SumAsync(e => e.Kind == FeeKind.Charge ? e.Amount : -e.Amount, ct).ConfigureAwait(false);
        var truncated = entries.Count > MaxEntries;
        if (truncated) entries.RemoveAt(MaxEntries);
        return new FeeAccount(company.Id, company.Name, plan?.Amount, plan?.Since, entries, balance, truncated);
    }

    /// <summary>Aylık ücreti koyar ya da değiştirir; <paramref name="amount"/> null ise kaldırır (hareketler kalır).</summary>
    public async Task SetPlanAsync(Guid userId, Guid companyId, decimal? amount, DateOnly since, CancellationToken ct)
    {
        await EnsureOwnerAsync(userId, companyId, ct).ConfigureAwait(false);
        var plan = await db.ClientFees.SingleOrDefaultAsync(f => f.CompanyId == companyId, ct).ConfigureAwait(false);
        if (amount is null)
        {
            if (plan is not null) db.ClientFees.Remove(plan);
        }
        else if (plan is null)
        {
            db.ClientFees.Add(ClientFee.Create(companyId, amount.Value, since));
        }
        else
        {
            plan.Change(amount.Value, since);
        }
        await SaveAsync(ct).ConfigureAwait(false);
    }

    public async Task AddAsync(Guid userId, Guid companyId, FeeKind kind, DateOnly date, decimal amount, string? note, CancellationToken ct)
    {
        await EnsureOwnerAsync(userId, companyId, ct).ConfigureAwait(false);
        db.FeeEntries.Add(FeeEntry.Create(companyId, kind, date, amount, note, userId, clock.GetUtcNow()));
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Hareketi siler; başka firmanın ya da yok ise <see cref="CompanyNotFoundException"/>.</summary>
    public async Task DeleteAsync(Guid userId, Guid companyId, Guid entryId, CancellationToken ct)
    {
        await EnsureOwnerAsync(userId, companyId, ct).ConfigureAwait(false);
        var entry = await db.FeeEntries.SingleOrDefaultAsync(e => e.Id == entryId && e.CompanyId == companyId, ct).ConfigureAwait(false)
            ?? throw new CompanyNotFoundException();
        db.FeeEntries.Remove(entry);
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>
    /// Ayın ücretlerini tahakkuk ettirir: ücreti olan ve başlangıcı bu aydan sonra olmayan her firmaya, o ay için
    /// henüz tahakkuk yoksa ay sonu tarihli borç yazar. Eklenen sayıyı döndürür.
    /// </summary>
    public async Task<int> AccrueAsync(Guid userId, DateOnly month, CancellationToken ct)
    {
        var period = new DateOnly(month.Year, month.Month, 1);
        if (period.Year is < 2000 or > 2100) throw new DomainException("Ay geçersiz.");
        var owned = Owned(userId).Select(c => c.Id);
        var due = await db.ClientFees.AsNoTracking()
            .Where(f => owned.Contains(f.CompanyId) && f.Since <= period
                && !db.FeeEntries.Any(e => e.CompanyId == f.CompanyId && e.Period == period))
            .ToListAsync(ct).ConfigureAwait(false);
        var now = clock.GetUtcNow();
        var date = TaxCalendar.MonthEnd(period.Year, period.Month);
        var note = $"{TaxCalendar.Period(period.Year, period.Month)} ücreti";
        foreach (var plan in due)
            db.FeeEntries.Add(FeeEntry.Create(plan.CompanyId, FeeKind.Charge, date, plan.Amount, note, userId, now, period));
        await SaveAsync(ct).ConfigureAwait(false);
        return due.Count;
    }

    private async Task EnsureOwnerAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        if (!await Owned(userId).AnyAsync(c => c.Id == companyId, ct).ConfigureAwait(false)) throw new CompanyNotFoundException();
    }

    private async Task SaveAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            db.ChangeTracker.Clear();
            throw new DomainException("Bu ayın ücretleri aynı anda başka sekmeden tahakkuk ettirildi; sayfayı yenileyin.");
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.ForeignKeyViolation })
        {
            db.ChangeTracker.Clear();
            throw new CompanyNotFoundException();
        }
    }
}
