using System.Globalization;
using System.IO.Compression;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Exports;

public enum ExportKind
{
    /// <summary>Tahmini yevmiye (fiş aktarımı).</summary>
    Journal,

    /// <summary>Fatura listesi (muhasebe programının fatura aktarımı).</summary>
    Invoices,

    /// <summary>GİB İndirilecek KDV Listesi.</summary>
    VatList,
}

public enum ExportFormat
{
    Xlsx,
    Csv,
}

public sealed record ExportFile(string Name, string ContentType, byte[] Data);

/// <summary>Firmanın bir aylık aktarım özeti.</summary>
public sealed record ExportSummary(
    Guid CompanyId, string CompanyName, DateOnly Month, int Approved, int Exported, int Waiting, int NoLines, int Purchases);

/// <summary>Büro sahibinin düzenleyebildiği aktarım ayarı.</summary>
public sealed record OfficeExports(Guid OfficeId, string OfficeName, ExportSettings Settings);

/// <summary>
/// Muhasebe programına aktarım. Yalnız müşavir (büro sahibi ya da atanmış çalışan) aktarır; görülemeyen firma null
/// (404). Biçimler firmanın bürosunun ayarından gelir; ayarı yalnız büro sahibi değiştirir.
/// </summary>
public sealed class ExportService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Tek dosyada en çok belge (bellek sınırı). Aylık listede aşılması beklenmez.</summary>
    public const int DocumentLimit = 20_000;

    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);
    private static readonly DocStatus[] Booked = [DocStatus.Approved, DocStatus.Exported];

    public DateOnly ThisMonth
    {
        get
        {
            var today = DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TurkeyOffset).DateTime);
            return new DateOnly(today.Year, today.Month, 1);
        }
    }

    public async Task<ExportSummary?> SummaryAsync(Guid userId, Guid companyId, DateOnly month, CancellationToken ct)
    {
        if (await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) is not { } company) return null;
        month = First(month);
        // Sayım veritabanında; taslak ve ret sayılmaz (mükellef taslak yığarak sayfayı ağırlaştıramaz).
        var counts = await InMonth(db.Documents.AsNoTracking().Where(d => d.CompanyId == companyId
                && (d.Status == DocStatus.Approved || d.Status == DocStatus.Exported || d.Status == DocStatus.Sent || d.Status == DocStatus.Question)), month)
            .GroupBy(d => new { d.Status, d.Direction, NoLines = d.Lines.Count == 0 })
            .Select(g => new { g.Key.Status, g.Key.Direction, g.Key.NoLines, Count = g.Count() })
            .ToListAsync(ct).ConfigureAwait(false);
        int Count(Func<DocStatus, bool> status) => counts.Where(c => status(c.Status)).Sum(c => c.Count);
        var booked = counts.Where(c => c.Status.Booked()).ToList();
        return new ExportSummary(company.Id, company.Name, month,
            Count(s => s == DocStatus.Approved), Count(s => s == DocStatus.Exported), Count(s => s is DocStatus.Sent or DocStatus.Question),
            booked.Where(c => c.NoLines).Sum(c => c.Count), booked.Where(c => c.Direction == Direction.Purchase).Sum(c => c.Count));
    }

    /// <summary>
    /// Aktarım dosyası. Yevmiye ve fatura listesine onaylı belgeler (istenirse daha önce aktarılanlar da) girer;
    /// İndirilecek KDV listesi dönemin bütün kayıtlı alışlarını içerir. Yevmiye birden çok dosyaya bölünürse zip döner.
    /// </summary>
    public async Task<ExportFile?> BuildAsync(Guid userId, Guid companyId, ExportKind kind, ExportFormat format, DateOnly month,
        bool includeExported, CancellationToken ct)
    {
        if (!Enum.IsDefined(kind) || !Enum.IsDefined(format)) return null;
        if (await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) is not { } company) return null;
        // Dosya üretimi bellek ister: sunucuda aynı anda en çok iki aktarım.
        if (!await Gate.WaitAsync(TimeSpan.FromSeconds(10), ct).ConfigureAwait(false))
            throw new DomainException("Şu anda başka aktarımlar hazırlanıyor; biraz sonra tekrar deneyin.");
        try
        {
            return await BuildCoreAsync(company, kind, format, month, includeExported, ct).ConfigureAwait(false);
        }
        finally
        {
            Gate.Release();
        }
    }

    private static readonly SemaphoreSlim Gate = new(2, 2);

    private async Task<ExportFile> BuildCoreAsync(Company company, ExportKind kind, ExportFormat format, DateOnly month,
        bool includeExported, CancellationToken ct)
    {
        var companyId = company.Id;
        month = First(month);
        var settings = company.OfficeId is { } officeId
            ? Office(await db.Offices.AsNoTracking().Where(o => o.Id == officeId).Select(o => o.ExportSettings).SingleOrDefaultAsync(ct).ConfigureAwait(false))
            : ExportSettings.Default;

        var statuses = kind == ExportKind.VatList || includeExported ? Booked : [DocStatus.Approved];
        var docs = await InMonth(db.Documents.AsNoTracking().Where(d => d.CompanyId == companyId && statuses.Contains(d.Status)), month)
            .OrderBy(d => d.Date).ThenBy(d => d.CreatedAt)
            .Take(DocumentLimit + 1)
            .ToListAsync(ct).ConfigureAwait(false);
        if (docs.Count > DocumentLimit) throw new DomainException($"Bir dosyaya en çok {DocumentLimit:N0} belge sığar.");

        var stem = kind switch
        {
            ExportKind.Journal => "yevmiye",
            ExportKind.Invoices => "faturalar",
            _ => "indirilecek-kdv",
        } + "-" + month.ToString("yyyy-MM", CultureInfo.InvariantCulture);
        var config = new PostingConfig();

        switch (kind)
        {
            case ExportKind.Journal:
            {
                var l = settings.Journal;
                var tables = JournalExport.Tables(docs, company, config, l);
                var files = tables.Select((t, i) => format == ExportFormat.Xlsx
                    ? new ExportFile(Name(stem, i, tables.Count, ".xlsx"), XlsxContentType, XlsxWriter.Write(t))
                    : new ExportFile(Name(stem, i, tables.Count, ".csv"), CsvContentType(l.Cp1254), Csv.Bytes(t.ToCsv(l.Separator), l.Cp1254)))
                    .ToList();
                return files.Count == 1 ? files[0] : new ExportFile(stem + ".zip", "application/zip", Zip(files));
            }
            case ExportKind.Invoices:
                return Single(stem, format, ListExports.Invoices(docs, settings.Invoices));
            default:
                return Single(stem, format, ListExports.VatList(docs, company, config, month, settings.VatList));
        }
    }

    /// <summary>
    /// Ayın onaylı belgelerini "aktarıldı" yapar (dosya indirilip programa alındıktan sonra). Yalnız
    /// <paramref name="through"/> anına kadar onaylananlar: sayfa açıldıktan sonra onaylanan belge işaretlenmez.
    /// </summary>
    public async Task<int?> MarkExportedAsync(Guid userId, Guid companyId, DateOnly month, DateTimeOffset through, CancellationToken ct)
    {
        if (await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) is null) return null;
        through = through.ToUniversalTime();
        var docs = await InMonth(db.Documents.Where(d => d.CompanyId == companyId && d.Status == DocStatus.Approved
                && d.ReviewedAt != null && d.ReviewedAt <= through), First(month))
            .ToListAsync(ct).ConfigureAwait(false);
        foreach (var d in docs) d.MarkExported();
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        return docs.Count;
    }

    /// <summary>Kullanıcının sahibi olduğu büronun ayarı; büro sahibi değilse null.</summary>
    public async Task<OfficeExports?> SettingsAsync(Guid userId, CancellationToken ct)
    {
        var office = await OwnedOffice(userId).AsNoTracking().FirstOrDefaultAsync(ct).ConfigureAwait(false);
        return office is null ? null : new OfficeExports(office.Id, office.Name, office.ExportLayouts);
    }

    /// <exception cref="DomainException">Kullanıcı bu büronun sahibi değil.</exception>
    public async Task SaveSettingsAsync(Guid userId, Guid officeId, ExportSettings settings, CancellationToken ct)
    {
        var office = await OwnedOffice(userId).Where(o => o.Id == officeId).SingleOrDefaultAsync(ct).ConfigureAwait(false)
            ?? throw new DomainException("Aktarım ayarını yalnız büro sahibi değiştirebilir.");
        office.SetExports(settings);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
    }

    public const string XlsxContentType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    private static string CsvContentType(bool cp1254) => "text/csv; charset=" + (cp1254 ? "windows-1254" : "utf-8");

    private static ExportSettings Office(string? json) => ExportSettings.Decode(json);

    private static ExportFile Single(string stem, ExportFormat format, ExportTable table) => format == ExportFormat.Xlsx
        ? new ExportFile(stem + ".xlsx", XlsxContentType, XlsxWriter.Write(table))
        : new ExportFile(stem + ".csv", CsvContentType(false), Csv.Bytes(table.ToCsv(";"), cp1254: false));

    private static string Name(string stem, int index, int count, string extension) =>
        count == 1 ? stem + extension : $"{stem}-{index + 1}{extension}";

    private static byte[] Zip(IEnumerable<ExportFile> files)
    {
        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
        {
            foreach (var f in files)
            {
                using var s = zip.CreateEntry(f.Name, CompressionLevel.Optimal).Open();
                s.Write(f.Data);
            }
        }
        return ms.ToArray();
    }

    private static DateOnly First(DateOnly month) => new(month.Year, month.Month, 1);

    /// <summary>Belge tarihi ayın içinde; tarihsiz belgede eklenme günü (Türkiye saati) sayılır.</summary>
    private static IQueryable<Document> InMonth(IQueryable<Document> docs, DateOnly month)
    {
        var next = month.AddMonths(1);
        var from = new DateTimeOffset(month.ToDateTime(TimeOnly.MinValue), TurkeyOffset).ToUniversalTime();
        var to = new DateTimeOffset(next.ToDateTime(TimeOnly.MinValue), TurkeyOffset).ToUniversalTime();
        return docs.Where(d => (d.Date != null && d.Date >= month && d.Date < next) || (d.Date == null && d.CreatedAt >= from && d.CreatedAt < to));
    }

    private IQueryable<Office> OwnedOffice(Guid userId) =>
        db.Offices.Where(o => o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner)).OrderBy(o => o.CreatedAt);

    /// <summary>Kullanıcının müşavir olarak gördüğü firma; değilse null.</summary>
    private Task<Company?> AdvisorCompanyAsync(Guid userId, Guid companyId, CancellationToken ct) =>
        db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .Select(x => x.Company)
            .SingleOrDefaultAsync(ct);
}
