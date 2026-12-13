using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Documents;

/// <summary>Belge isteği ve kişinin bu firmadaki rolü. <see cref="DocumentTitle"/>: yanıttaki belgenin başlığı,
/// <see cref="DocumentDraft"/>: belge henüz gönderilmemiş taslak (müşavir kuyruğunda yok).</summary>
public sealed record RequestView(
    DocumentRequest Request, string CompanyName, CompanyRole Role, string? DocumentTitle, bool DocumentDraft, uint Version)
{
    /// <summary>Açık istek; firmayı gören herkes (mükellef, müşavir) yanıtlayabilir.</summary>
    public bool CanAnswer => Request.Status == RequestStatus.Open;

    /// <summary>Kapatma ve yeniden açma yalnız müşavir.</summary>
    public bool CanReview => Role.IsAdvisor() && Request.Status != RequestStatus.Closed;
}

/// <summary>Masa sayıları: mükellefin yanıtlayacağı (açık) ve müşavirin bakacağı (yanıtlanmış) istekler.</summary>
public sealed record RequestCounts(int Open, int Answered);

/// <summary>İstek yok ya da görülemiyor; ayırt edilmez (404).</summary>
public sealed class RequestNotFoundException() : Exception("İstek bulunamadı.");

/// <summary>
/// Eksik belge istekleri. Müşavir (büro sahibi, atanmış çalışan) açar, kapatır, yeniden açar; firmayı gören herkes açık
/// isteği belgeyle ya da notla yanıtlar. Görülemeyen firma ve istek "yok" sayılır (<see cref="CompanyAccess"/>).
/// </summary>
public sealed class RequestService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Açık ve yanıtlanmış (kapanmamış) istek sınırı.</summary>
    public const int MaxOpenPerCompany = 200;
    public const int ListLimit = 500;

    /// <summary>Kişinin gördüğü firmaların istekleri: önce açık, sonra yanıtlanmış, son gün ve eklenme sırasıyla.</summary>
    public async Task<IReadOnlyList<RequestView>> ListAsync(Guid userId, RequestStatus? status, Guid? companyId, CancellationToken ct)
    {
        var rows = await (
                from x in db.Companies.VisibleWithRole(userId)
                join r in db.DocumentRequests.AsNoTracking() on x.Company.Id equals r.CompanyId
                where (companyId == null || r.CompanyId == companyId) && (status == null || r.Status == status)
                // Durum metin saklanır: sıra açıkça verilir (alfabetik değil).
                orderby r.Status == RequestStatus.Open ? 0 : r.Status == RequestStatus.Answered ? 1 : 2, r.Due ?? DateOnly.MaxValue, r.CreatedAt
                select new { Request = r, x.Company.Name, x.Role, Version = EF.Property<uint>(r, CompanyConfiguration.CompanyVersion) })
            .Take(ListLimit)
            .ToListAsync(ct).ConfigureAwait(false);
        var titles = await TitlesAsync(rows.Select(r => r.Request.DocumentId), ct).ConfigureAwait(false);
        return [.. rows.Select(r => new RequestView(r.Request, r.Name, r.Role, Title(titles, r.Request.DocumentId), Draft(titles, r.Request.DocumentId), r.Version))];
    }

    /// <summary>İstek; görülemiyorsa null.</summary>
    public async Task<RequestView?> GetAsync(Guid userId, Guid requestId, CancellationToken ct)
    {
        var row = await (
                from r in db.DocumentRequests.AsNoTracking()
                where r.Id == requestId
                join x in db.Companies.VisibleWithRole(userId) on r.CompanyId equals x.Company.Id
                select new { Request = r, x.Company.Name, x.Role, Version = EF.Property<uint>(r, CompanyConfiguration.CompanyVersion) })
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
        if (row is null) return null;
        var titles = await TitlesAsync([row.Request.DocumentId], ct).ConfigureAwait(false);
        return new RequestView(row.Request, row.Name, row.Role, Title(titles, row.Request.DocumentId), Draft(titles, row.Request.DocumentId), row.Version);
    }

    /// <summary>Mükellefin üyesi olduğu firmalardaki açık, müşavirin baktığı firmalardaki yanıtlanmış istek sayısı.</summary>
    public async Task<RequestCounts> CountsAsync(Guid userId, CancellationToken ct)
    {
        var counts = await (
                from x in db.Companies.VisibleWithRole(userId)
                join r in db.DocumentRequests on x.Company.Id equals r.CompanyId
                where (x.Role == CompanyRole.Member && r.Status == RequestStatus.Open)
                    || ((x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff) && r.Status == RequestStatus.Answered)
                group r by r.Status into g
                select new { g.Key, Count = g.Count() })
            .ToListAsync(ct).ConfigureAwait(false);
        return new RequestCounts(
            counts.FirstOrDefault(c => c.Key == RequestStatus.Open)?.Count ?? 0,
            counts.FirstOrDefault(c => c.Key == RequestStatus.Answered)?.Count ?? 0);
    }

    /// <exception cref="CompanyNotFoundException">Firma yok ya da görülemiyor.</exception>
    /// <exception cref="DomainException">Kişi müşavir değil, girdi geçersiz ya da açık istek sınırı aşıldı.</exception>
    public async Task<Guid> CreateAsync(Guid userId, Guid companyId, string title, string? note, DateOnly? due, CancellationToken ct)
    {
        var role = await db.Companies.VisibleWithRole(userId).Where(x => x.Company.Id == companyId)
            .Select(x => (CompanyRole?)x.Role).SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (!role.IsAdvisor()) throw new DomainException("Belgeyi yalnız müşavir ister.");
        var request = DocumentRequest.Create(companyId, title, note, due, userId, clock.GetUtcNow());
        // Kapalılar sayılmaz (silme yolu yok; uzun ömürlü firma tavana takılmasın).
        if (await db.DocumentRequests.CountAsync(r => r.CompanyId == companyId && r.Status != RequestStatus.Closed, ct).ConfigureAwait(false) >= MaxOpenPerCompany)
            throw new DomainException($"Bu firmada {MaxOpenPerCompany} kapanmamış istek var; önce bazılarını kapatın.");
        db.DocumentRequests.Add(request);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        return request.Id;
    }

    /// <summary>Açık isteği belgeyle (aynı firmada) ve/veya notla yanıtlar.</summary>
    /// <exception cref="RequestNotFoundException">İstek yok ya da görülemiyor.</exception>
    /// <exception cref="DomainException">İstek açık değil, yanıt boş, belge bu firmada değil ya da arada değişti.</exception>
    public async Task AnswerAsync(Guid userId, Guid requestId, Guid? documentId, string? reply, uint version, CancellationToken ct)
    {
        var request = await TrackedAsync(userId, requestId, version, null, ct).ConfigureAwait(false);
        if (documentId is { } docId
            && !await db.Documents.AnyAsync(d => d.Id == docId && d.CompanyId == request.CompanyId, ct).ConfigureAwait(false))
            throw new DomainException("Seçilen belge bulunamadı.");
        request.Answer(documentId, reply, userId, clock.GetUtcNow());
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Müşavir kapatır (yanıtlanmışsa tamamlandı, açıksa iptal).</summary>
    /// <exception cref="RequestNotFoundException">İstek yok ya da görülemiyor.</exception>
    /// <exception cref="DomainException">Kişi müşavir değil, istek kapalı ya da arada değişti.</exception>
    public async Task CloseAsync(Guid userId, Guid requestId, uint version, CancellationToken ct)
    {
        var request = await TrackedAsync(userId, requestId, version, "İsteği yalnız müşavir kapatır.", ct).ConfigureAwait(false);
        request.Close(clock.GetUtcNow());
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Yanıt yetersizse müşavir yeniden açar.</summary>
    /// <exception cref="RequestNotFoundException">İstek yok ya da görülemiyor.</exception>
    /// <exception cref="DomainException">Kişi müşavir değil, istek yanıtlanmış değil ya da arada değişti.</exception>
    public async Task ReopenAsync(Guid userId, Guid requestId, uint version, CancellationToken ct)
    {
        var request = await TrackedAsync(userId, requestId, version, "İsteği yalnız müşavir yeniden açar.", ct).ConfigureAwait(false);
        request.Reopen();
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <param name="advisorOnly">Verilirse müşavir olmayan bu iletiyle reddedilir (sürüm denetiminden önce).</param>
    private async Task<DocumentRequest> TrackedAsync(Guid userId, Guid requestId, uint version, string? advisorOnly, CancellationToken ct)
    {
        var request = await db.DocumentRequests.SingleOrDefaultAsync(r => r.Id == requestId, ct).ConfigureAwait(false)
            ?? throw new RequestNotFoundException();
        var role = await db.Companies.VisibleWithRole(userId).Where(x => x.Company.Id == request.CompanyId)
            .Select(x => (CompanyRole?)x.Role).SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new RequestNotFoundException();
        if (advisorOnly is not null && !role.IsAdvisor()) throw new DomainException(advisorOnly);
        var stored = db.Entry(request).Property<uint>(CompanyConfiguration.CompanyVersion);
        if (stored.CurrentValue != version) throw Changed();
        stored.OriginalValue = version;
        return request;
    }

    private async Task<Dictionary<Guid, (string Title, bool Draft)>> TitlesAsync(IEnumerable<Guid?> ids, CancellationToken ct)
    {
        var wanted = ids.OfType<Guid>().Distinct().ToList();
        if (wanted.Count == 0) return [];
        var docs = await db.Documents.AsNoTracking().Where(d => wanted.Contains(d.Id)).ToListAsync(ct).ConfigureAwait(false);
        return docs.ToDictionary(d => d.Id, d => (d.Title, d.Status == DocStatus.Draft));
    }

    private static string? Title(Dictionary<Guid, (string Title, bool Draft)> titles, Guid? id) =>
        id is { } d && titles.TryGetValue(d, out var t) ? t.Title : null;

    private static bool Draft(Dictionary<Guid, (string Title, bool Draft)> titles, Guid? id) =>
        id is { } d && titles.TryGetValue(d, out var t) && t.Draft;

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
        catch (DbUpdateException ex) when (ex.InnerException is Npgsql.PostgresException { SqlState: Npgsql.PostgresErrorCodes.ForeignKeyViolation })
        {
            // Seçilen taslak denetimden sonra silindi.
            throw new DomainException("Seçilen belge bulunamadı.");
        }
    }

    private static DomainException Changed() => new("İstek bu arada değişti. Sayfayı yenileyip tekrar deneyin.");
}
