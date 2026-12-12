using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Books;

/// <summary>
/// Defter ve rapor hesabının girdisi: firmanın taslak ve ret dışındaki bütün belgeleri (KDV devri ilk aydan zincirlenir,
/// cari onay bekleyenleri de sayar), mobilin yan kayıtları ve elle fişler. <see cref="Unreadable"/>: okunamayan yan kayıt sayısı.
/// </summary>
public sealed record BooksData(
    Company Company, IReadOnlyList<Document> Documents, IReadOnlyList<AssetEntry> Assets, IReadOnlyList<EmployeeEntry> Employees,
    IReadOnlyList<MoveEntry> Moves, int Unreadable, IReadOnlyList<Mizan.Domain.Books.ManualEntry>? Manual = null)
{
    public IReadOnlyList<Mizan.Domain.Books.ManualEntry> ManualEntries => Manual ?? [];
}

/// <summary>
/// Defterler, bordro, cari ve beyanname taslakları için veri. Yalnız firmanın müşavirine (büro sahibi ya da atanmış çalışan);
/// başkasına firma "yok" (null). Hesaplar <c>Mizan.Domain.Books</c>'ta; bu sınıf yalnız okur, hiçbir şey yazmaz.
/// </summary>
public sealed class BooksService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Bir firmada hesaba katılan en çok belge (bellek sınırı).</summary>
    public const int DocumentLimit = 50_000;

    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);

    /// <summary>Hesap bellek ve işlemci ister: sunucuda aynı anda en çok iki firma defteri (yükleme + hesap).</summary>
    private static readonly SemaphoreSlim Gate = new(2, 2);

    /// <summary>Bugün, Türkiye saatiyle.</summary>
    public DateOnly Today => DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TurkeyOffset).DateTime);

    /// <summary>Şimdi, Türkiye saatiyle (hatırlatmalar).</summary>
    public DateTime LocalNow => clock.GetUtcNow().ToOffset(TurkeyOffset).DateTime;

    /// <summary>
    /// Firmanın verisini yükler; <paramref name="compute"/> (sayfanın hesabı) da kilidin içinde çalışır, böylece "aynı anda
    /// en çok iki" sınırı yüklemeyle birlikte hesabı da kapsar.
    /// </summary>
    /// <exception cref="DomainException">Belge sayısı sınırı aşıldı ya da sunucu meşgul.</exception>
    public async Task<BooksData?> LoadAsync(Guid userId, Guid companyId, CancellationToken ct, Action<BooksData>? compute = null)
    {
        var company = await db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .Select(x => x.Company)
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
        if (company is null) return null;

        if (!await Gate.WaitAsync(TimeSpan.FromSeconds(10), ct).ConfigureAwait(false))
            throw new DomainException("Şu anda başka defterler hesaplanıyor; biraz sonra tekrar deneyin.");
        try
        {
            var docs = await db.Documents.AsNoTracking()
                .Where(d => d.CompanyId == companyId && d.Status != DocStatus.Draft && d.Status != DocStatus.Rejected)
                .OrderBy(d => d.Date).ThenBy(d => d.CreatedAt)
                .Take(DocumentLimit + 1)
                .ToListAsync(ct).ConfigureAwait(false);
            if (docs.Count > DocumentLimit)
                throw new DomainException($"Bu firmada {DocumentLimit:N0}'den çok belge var; defter sayfası bu kadarını hesaplayamaz.");

            var records = await db.CompanyRecords.AsNoTracking()
                .Where(r => r.CompanyId == companyId)
                .OrderBy(r => r.Id)
                .Select(r => new { r.Id, r.Kind, r.Data })
                .ToListAsync(ct).ConfigureAwait(false);
            var assets = new List<AssetEntry>();
            var employees = new List<EmployeeEntry>();
            var moves = new List<MoveEntry>();
            var unreadable = 0;
            foreach (var r in records)
            {
                var ok = r.Kind switch
                {
                    RecordKind.Asset => Add(assets, RecordContent.Asset(r.Id, r.Data)),
                    RecordKind.Employee => Add(employees, RecordContent.Employee(r.Id, r.Data)),
                    _ => Add(moves, RecordContent.Move(r.Id, r.Data)),
                };
                if (!ok) unreadable++;
            }
            var manual = await db.ManualEntries.AsNoTracking()
                .Where(e => e.CompanyId == companyId)
                .OrderBy(e => e.Date).ThenBy(e => e.CreatedAt)
                .Take(JournalService.MaxPerCompany)
                .ToListAsync(ct).ConfigureAwait(false);
            var data = new BooksData(company, docs, assets, employees, moves, unreadable, manual);
            compute?.Invoke(data);
            return data;
        }
        finally
        {
            Gate.Release();
        }
    }

    private static bool Add<T>(List<T> list, T? item) where T : class
    {
        if (item is null) return false;
        list.Add(item);
        return true;
    }
}
