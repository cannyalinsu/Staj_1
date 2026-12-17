using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;
using Npgsql;

namespace Mizan.Infrastructure.Offices;

/// <summary>Çizelgede bir hücre: beyan bu firmada yoksa <see cref="Applies"/> false.</summary>
public sealed record FilingCell(FilingKind Kind, bool Applies, DateOnly Due, FilingState? State, DateOnly? FiledOn, string Note);

public sealed record FilingRow(Guid CompanyId, string CompanyName, BookType BookType, IReadOnlyList<FilingCell> Cells);

public sealed record FilingBoard(DateOnly Period, IReadOnlyList<FilingKind> Columns, IReadOnlyList<FilingRow> Rows, bool Truncated);

/// <summary>
/// Beyan durum çizelgesi: müşavirin (büro sahibi ya da atanmış çalışan) firmalarında bir dönemin beyanları verildi mi.
/// Gönderim GİB'de yapılır; burada yalnız işaret tutulur. Başkasının firması "yok" sayılır (<see cref="CompanyNotFoundException"/>).
/// </summary>
public sealed class FilingService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Çizelgede en çok firma.</summary>
    public const int MaxCompanies = 500;

    public async Task<FilingBoard> BoardAsync(Guid userId, DateOnly month, CancellationToken ct)
    {
        var period = new DateOnly(month.Year, month.Month, 1);
        var companies = await db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff)
            .OrderBy(x => x.Company.Name).ThenBy(x => x.Company.Id)
            .Select(x => new { x.Company.Id, x.Company.Name, x.Company.BookType })
            .Take(MaxCompanies + 1)
            .ToListAsync(ct).ConfigureAwait(false);
        var truncated = companies.Count > MaxCompanies;
        if (truncated) companies.RemoveAt(MaxCompanies);
        var ids = companies.Select(c => c.Id).ToList();
        var filings = await db.Filings.AsNoTracking()
            .Where(f => ids.Contains(f.CompanyId) && f.Period == period)
            .ToListAsync(ct).ConfigureAwait(false);
        var byKey = filings.ToDictionary(f => (f.CompanyId, f.Kind));
        var columns = FilingRules.Columns(period);
        var rows = companies.Select(c => new FilingRow(c.Id, c.Name, c.BookType, [.. columns.Select(k =>
        {
            var f = byKey.GetValueOrDefault((c.Id, k));
            return new FilingCell(k, FilingRules.Applies(k, period, c.BookType), FilingRules.Due(k, period, c.BookType),
                f?.State, f?.FiledOn, f?.Note ?? "");
        })])).ToList();
        return new FilingBoard(period, columns, rows, truncated);
    }

    /// <summary>Hücreyi işaretler; <paramref name="state"/> null ise işaret kalkar (bekliyor).</summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi firmanın müşaviri değil.</exception>
    public async Task SetAsync(Guid userId, Guid companyId, FilingKind kind, DateOnly month, FilingState? state, DateOnly? filedOn,
        string? note, CancellationToken ct)
    {
        var period = new DateOnly(month.Year, month.Month, 1);
        var company = await db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .Select(x => new { x.Company.BookType })
            .SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (!FilingRules.Applies(kind, period, company.BookType)) throw new DomainException("Bu beyan bu firmada bu dönemde yok.");

        var filing = await db.Filings.SingleOrDefaultAsync(f => f.CompanyId == companyId && f.Kind == kind && f.Period == period, ct)
            .ConfigureAwait(false);
        if (state is null)
        {
            if (filing is not null) db.Filings.Remove(filing);
        }
        else
        {
            if (filing is null)
            {
                filing = Filing.Create(companyId, kind, period, userId, clock.GetUtcNow());
                db.Filings.Add(filing);
            }
            filing.Set(state.Value, filedOn, note, userId, clock.GetUtcNow());
        }
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            throw new DomainException("Bu beyan aynı anda başka biri tarafından işaretlendi; sayfayı yenileyin.");
        }
        catch (DbUpdateConcurrencyException)
        {
            throw new DomainException("Bu beyan aynı anda başka biri tarafından değiştirildi; sayfayı yenileyin.");
        }
    }
}
