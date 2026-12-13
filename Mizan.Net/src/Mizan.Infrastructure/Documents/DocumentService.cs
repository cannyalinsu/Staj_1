using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using Mizan.Infrastructure.Books;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Documents;

public sealed record QueueSummary(Guid CompanyId, string CompanyName, int Waiting, int Questions);

public sealed record QueueRow(
    Guid Id, DocType Type, Direction Direction, DocStatus Status, DateOnly? Date, string Title,
    decimal? Total, Issue Headline, bool Ready, string? Note, uint Version, int Unsure = 0, int Missing = 0);

/// <summary>Belge listesi satırı (mobil): içerik ve sürüm; denetim ayrıntısı tekil görünümde.</summary>
public sealed record DocumentRow(Document Document, uint Version);

/// <summary>Mükellef masası: durum sayıları ve yanıt bekleyen belgeler.</summary>
public sealed record MemberDesk(int Drafts, int ToFix, int Waiting, int Approved, IReadOnlyList<Document> Attention)
{
    public const int AttentionLimit = 10;
}

/// <summary>Saklanan belge dosyası.</summary>
public sealed record StoredFile(byte[] Data, FileKind Kind);

/// <summary>Toplu onay sonucu: atlananlar arada değişmiş ya da artık kuyrukta olmayan belgeler.</summary>
public sealed record BulkApproval(int Approved, int Skipped);

public sealed record CompanyInbox(Guid CompanyId, string CompanyName, IReadOnlyList<QueueRow> Waiting, IReadOnlyList<QueueRow> Questions);

public sealed record DocumentView(
    Document Document, Guid CompanyId, string CompanyName, CompanyRole Role,
    IReadOnlyList<Issue> Issues, IReadOnlyList<Entry> Entries, uint Version)
{
    /// <summary>Karar (onay/soru/ret) yalnız müşavir tarafında ve belge müşavirdeyken.</summary>
    public bool CanReview => Role.IsAdvisor() && Document.Status is DocStatus.Sent or DocStatus.Question;
}

/// <summary>
/// Belge kullanım senaryoları. Her işlem önce firmanın görünürlüğünden (<see cref="CompanyAccess"/>),
/// karar işlemleri ayrıca müşavir rolünden geçer. Görülemeyen belge "yok" sayılır.
/// </summary>
public sealed class DocumentService(MizanDbContext db, TimeProvider clock, IDocumentImages images, IDocumentReader reader)
{
    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);

    /// <summary>Kuyrukta bir seferde gösterilen en çok belge.</summary>
    public const int QueueLimit = 300;

    /// <summary>"Bugün" Türkiye saatine göre (sunucu UTC'de çalışsa da gece yarısı kayması olmaz).</summary>
    private DateOnly Today => DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TurkeyOffset).DateTime);

    /// <summary>Müşavirin gördüğü firmalarda bekleyen ve soru sorulan belge sayıları (yalnız işi olanlar).</summary>
    public async Task<IReadOnlyList<QueueSummary>> SummaryAsync(Guid userId, CancellationToken ct)
    {
        var companies = db.Companies.VisibleWithRole(userId)
            .Where(x => x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff)
            .Select(x => x.Company);

        var rows = await companies
            .Select(c => new
            {
                c.Id,
                c.Name,
                Waiting = db.Documents.Count(d => d.CompanyId == c.Id && d.Status == DocStatus.Sent),
                Questions = db.Documents.Count(d => d.CompanyId == c.Id && d.Status == DocStatus.Question),
            })
            .Where(x => x.Waiting > 0 || x.Questions > 0)
            .ToListAsync(ct).ConfigureAwait(false);

        return [.. rows.OrderByDescending(r => r.Waiting).ThenBy(r => r.Name, StringComparer.Create(System.Globalization.CultureInfo.GetCultureInfo("tr-TR"), true))
            .Select(r => new QueueSummary(r.Id, r.Name, r.Waiting, r.Questions))];
    }

    /// <summary>Firmanın kuyruğu; firma görünmüyor ya da kullanıcı müşavir değilse null.</summary>
    public async Task<CompanyInbox?> QueueAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        var found = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false);
        if (found is null) return null;

        // Bir ekranda en çok QueueLimit belge (form alanı sınırı); kalanlar onaylandıkça gelir.
        var loaded = await db.Documents.AsNoTracking()
            .Where(d => d.CompanyId == companyId && (d.Status == DocStatus.Sent || d.Status == DocStatus.Question))
            .OrderBy(d => d.Date).ThenBy(d => d.CreatedAt)
            .Take(QueueLimit)
            .Select(d => new { Doc = d, Version = EF.Property<uint>(d, CompanyConfiguration.CompanyVersion) })
            .ToListAsync(ct).ConfigureAwait(false);
        var docs = loaded.Select(x => x.Doc).ToList();
        var others = await DuplicateCandidatesAsync(companyId, docs, ct).ConfigureAwait(false);

        QueueRow Row(Document d, uint version)
        {
            var issues = DocumentChecks.Check(d, found.Company, others, Today);
            var (unsure, missing) = FieldConfidence.Count(d);
            // Emin olunmayan ya da okunamayan alanı olan belge toplu onaya kendiliğinden seçilmez.
            return new QueueRow(d.Id, d.Type, d.Direction, d.Status, d.Date, d.Title, d.Total,
                DocumentChecks.Headline(d, issues), DocumentChecks.IsReady(issues) && unsure + missing == 0, d.Note, version,
                unsure, missing);
        }

        return new CompanyInbox(companyId, found.Company.Name,
            [.. loaded.Where(x => x.Doc.Status == DocStatus.Sent).Select(x => Row(x.Doc, x.Version))],
            [.. loaded.Where(x => x.Doc.Status == DocStatus.Question).Select(x => Row(x.Doc, x.Version))]);
    }

    /// <summary>Belge, denetimler ve önerilen yevmiye. Görülemiyorsa null.</summary>
    public async Task<DocumentView?> GetAsync(Guid userId, Guid documentId, CancellationToken ct)
    {
        // Belge ve sürümü tek sorguda: sayfa gösterdiği içeriğin sürümünü taşır.
        var loaded = await db.Documents.AsNoTracking().Where(d => d.Id == documentId)
            .Select(d => new { Doc = d, Version = EF.Property<uint>(d, CompanyConfiguration.CompanyVersion) })
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);
        if (loaded is null) return null;
        var doc = loaded.Doc;
        var found = await db.Companies.VisibleWithRole(userId).AsNoTracking()
            .SingleOrDefaultAsync(x => x.Company.Id == doc.CompanyId, ct).ConfigureAwait(false);
        if (found is null) return null;

        var others = await DuplicateCandidatesAsync(doc.CompanyId, [doc], ct).ConfigureAwait(false);
        var issues = DocumentChecks.Check(doc, found.Company, others, Today);
        return new DocumentView(doc, found.Company.Id, found.Company.Name, found.Role, issues,
            Posting.Suggest(doc, found.Company), loaded.Version);
    }

    /// <summary>
    /// Seçilen belgeleri, ekranda görülen sürümleriyle onaylar. Yalnız bu firmanın gönderilmiş ve
    /// o andan beri değişmemiş belgeleri onaylanır; arada soru sorulan/düzenlenen ya da başka firmanın
    /// belgesi atlanır (sayısı bildirilir). Soru sorulmuş belge toplu onaylanmaz: tek tek açılıp karar verilir.
    /// </summary>
    public async Task<BulkApproval> ApproveAsync(Guid userId, Guid companyId,
        IReadOnlyCollection<(Guid Id, uint Version)> picks, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(picks);
        var company = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new DocumentNotFoundException();
        var wanted = picks.Take(QueueLimit).GroupBy(p => p.Id).ToDictionary(g => g.Key, g => g.First().Version);
        if (wanted.Count == 0) return new BulkApproval(0, 0);

        var ids = wanted.Keys.ToList();
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var locked = await PeriodGuard.HoldAsync(db, companyId, ct).ConfigureAwait(false);
        var docs = await db.Documents
            .Where(d => d.CompanyId == companyId && ids.Contains(d.Id) && d.Status == DocStatus.Sent)
            .ToListAsync(ct).ConfigureAwait(false);
        var now = clock.GetUtcNow();
        var approved = 0;
        foreach (var d in docs)
        {
            var version = db.Entry(d).Property<uint>(CompanyConfiguration.CompanyVersion);
            if (version.CurrentValue != wanted[d.Id]) continue;
            if (PeriodGuard.IsLocked(locked, d.Day)) continue;   // kilitli döneme düşen belge atlanır (sayıya girer)
            d.Approve(userId, now);
            approved++;
        }
        await SaveAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return new BulkApproval(approved, wanted.Count - approved);
    }

    /// <summary>
    /// Firmanın belgeleri, yeniden eskiye (mükellef ve müşavir; firmayı gören herkes).
    /// <paramref name="status"/> verilirse yalnız o durumdakiler. En çok <paramref name="take"/> belge.
    /// </summary>
    /// <exception cref="CompanyNotFoundException">Firma görülemiyor.</exception>
    public Task<IReadOnlyList<DocumentRow>> ListAsync(Guid userId, Guid companyId, DocStatus? status, int take, CancellationToken ct) =>
        ListByStatusAsync(userId, companyId, status is { } s ? [s] : [], take, ct);

    /// <summary>Firmanın belgeleri, yeniden eskiye; <paramref name="statuses"/> boşsa hepsi.</summary>
    /// <exception cref="CompanyNotFoundException">Firma görülemiyor.</exception>
    public async Task<IReadOnlyList<DocumentRow>> ListByStatusAsync(Guid userId, Guid companyId, IReadOnlyCollection<DocStatus> statuses, int take, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(statuses);
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        var query = db.Documents.AsNoTracking().Where(d => d.CompanyId == companyId);
        if (statuses.Count > 0)
        {
            var wanted = statuses.Distinct().ToList();
            query = query.Where(d => wanted.Contains(d.Status));
        }
        var rows = await query.OrderByDescending(d => d.CreatedAt)
            .Take(Math.Clamp(take, 1, 500))
            .Select(d => new { Doc = d, Version = EF.Property<uint>(d, CompanyConfiguration.CompanyVersion) })
            .ToListAsync(ct).ConfigureAwait(false);
        return [.. rows.Select(r => new DocumentRow(r.Doc, r.Version))];
    }

    /// <summary>
    /// Mükellefin masası: üyesi olduğu firmalardaki belgelerin durum sayıları ve yanıt bekleyen (soru/ret) son belgeler.
    /// </summary>
    public async Task<MemberDesk> MemberDeskAsync(Guid userId, CancellationToken ct)
    {
        var companyIds = db.Companies.Where(c => c.Members.Any(m => m.UserId == userId)).Select(c => c.Id);
        var counts = await db.Documents.Where(d => companyIds.Contains(d.CompanyId))
            .GroupBy(d => d.Status).Select(g => new { g.Key, Count = g.Count() })
            .ToDictionaryAsync(x => x.Key, x => x.Count, ct).ConfigureAwait(false);
        var attention = await db.Documents.AsNoTracking()
            .Where(d => companyIds.Contains(d.CompanyId) && (d.Status == DocStatus.Question || d.Status == DocStatus.Rejected))
            .OrderByDescending(d => d.ReviewedAt).Take(MemberDesk.AttentionLimit)
            .ToListAsync(ct).ConfigureAwait(false);
        int Count(DocStatus s) => counts.GetValueOrDefault(s);
        return new MemberDesk(Count(DocStatus.Draft), Count(DocStatus.Question) + Count(DocStatus.Rejected), Count(DocStatus.Sent),
            Count(DocStatus.Approved) + Count(DocStatus.Exported), attention);
    }

    /// <summary>Okunanı düzeltir (taslak, soru ya da ret durumunda; kuralı belge koyar).</summary>
    /// <exception cref="DocumentNotFoundException">Belge yok ya da görülemiyor.</exception>
    /// <returns>Yeni sürüm (sonraki değişiklikte verilir).</returns>
    public Task<uint> UpdateAsync(Guid userId, Guid documentId, DocumentData data, uint version, CancellationToken ct) =>
        ChangeAsync(userId, documentId, version, advisorOnly: false, (d, _) => d.Update(data), ct);

    /// <summary>Müşavire gönderir (taslak, ya da soru/ret sonrası düzeltilmiş belge).</summary>
    /// <exception cref="DocumentNotFoundException">Belge yok ya da görülemiyor.</exception>
    public Task<uint> SubmitAsync(Guid userId, Guid documentId, uint version, CancellationToken ct) =>
        ChangeAsync(userId, documentId, version, advisorOnly: false, (d, _) => d.Submit(), ct);

    /// <exception cref="DocumentNotFoundException">Belge yok, görülemiyor ya da kullanıcı müşavir değil.</exception>
    public Task<uint> AskAsync(Guid userId, Guid documentId, string note, uint version, CancellationToken ct) =>
        DecideAsync(userId, documentId, version, (d, now) => d.Ask(userId, note, now), ct);

    /// <exception cref="DocumentNotFoundException">Belge yok, görülemiyor ya da kullanıcı müşavir değil.</exception>
    public Task<uint> RejectAsync(Guid userId, Guid documentId, string note, uint version, CancellationToken ct) =>
        DecideAsync(userId, documentId, version, (d, now) => d.Reject(userId, note, now), ct);

    /// <exception cref="DocumentNotFoundException">Belge yok, görülemiyor ya da kullanıcı müşavir değil.</exception>
    public async Task<uint> ApproveOneAsync(Guid userId, Guid documentId, uint version, CancellationToken ct)
    {
        var doc = await TrackedAsync(userId, documentId, version, advisorOnly: true, ct).ConfigureAwait(false);
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var locked = await PeriodGuard.HoldAsync(db, doc.CompanyId, ct).ConfigureAwait(false);
        if (locked is { } through && doc.Day <= through) throw LockedPeriod(through);
        doc.Approve(userId, clock.GetUtcNow());
        await SaveAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return db.Entry(doc).Property<uint>(CompanyConfiguration.CompanyVersion).CurrentValue;
    }

    /// <summary>Kilitli döneme düşen işlem reddedilir (elle fiş ve belge onayı aynı ileti).</summary>
    public static DomainException LockedPeriod(DateOnly through) =>
        new($"Dönem {through.ToString("d MMMM yyyy", System.Globalization.CultureInfo.GetCultureInfo("tr-TR"))} tarihine kadar kilitli; "
            + "bu tarihteki kaydı değiştirmek için büro sahibi kilidi açmalı.");

    /// <summary>
    /// Firmaya belge ekler (mükellef ya da müşavir; mobil API ve örnek veri). <paramref name="submit"/> ise
    /// doğrudan müşavir kuyruğuna girer.
    /// </summary>
    /// <exception cref="CompanyNotFoundException">Firma görülemiyor.</exception>
    /// <param name="requestId">İstemcinin istek kimliği. Aynı kullanıcı aynı isteği yeniden gönderirse (yanıt yolda
    /// kaybolmuş tekrar denemesi) belge ikinci kez eklenmez, var olanın kimliği döner. Yalnız kullanıcının kendi
    /// belgelerinde aranır.</param>
    public async Task<Guid> CreateAsync(Guid userId, Guid companyId, DocSource source, DocumentData data, bool submit, CancellationToken ct,
        Guid? requestId = null)
    {
        await EnsureVisibleAsync(userId, companyId, ct).ConfigureAwait(false);
        if (requestId is { } given && await db.Documents.AsNoTracking().Where(d => d.CreatedBy == userId && d.ClientRequestId == given)
                .Select(d => new { d.Id, d.CompanyId }).SingleOrDefaultAsync(ct).ConfigureAwait(false) is { } existing)
        {
            return existing.CompanyId == companyId
                ? existing.Id
                : throw new DomainException("Bu istek başka bir firma için kullanıldı.");
        }

        var doc = Document.Create(companyId, userId, source, data, clock.GetUtcNow(), requestId);
        if (submit) doc.Submit();
        db.Documents.Add(doc);
        await SaveAsync(ct).ConfigureAwait(false);
        return doc.Id;
    }

    private Task<uint> DecideAsync(Guid userId, Guid documentId, uint version, Action<Document, DateTimeOffset> decide, CancellationToken ct) =>
        ChangeAsync(userId, documentId, version, advisorOnly: true, decide, ct);

    /// <summary>
    /// Fiş görüntüsünü yükler ya da değiştirir (mobil; firmayı gören herkes; onaylanmış belgede olmaz). Yalnız JPEG,
    /// meta veri atılarak saklanır.
    /// </summary>
    /// <returns>Yeni sürüm.</returns>
    /// <exception cref="DocumentNotFoundException">Belge yok ya da görülemiyor.</exception>
    public Task<uint> SaveImageAsync(Guid userId, Guid documentId, uint version, byte[] data, CancellationToken ct)
    {
        var jpeg = JpegImage.Clean(data) ?? throw new DomainException("Görüntü okunamadı. JPEG olmalı, en çok 2 MB.");
        return SaveFileAsync(userId, documentId, version, new CleanFile(FileKind.Jpeg, jpeg), ct);
    }

    /// <summary>
    /// Denetlenmiş dosyayı (<see cref="DocumentFile.Read"/>) belgeye ekler ya da değiştirir (firmayı gören herkes;
    /// onaylanmış belgede olmaz).
    /// </summary>
    /// <returns>Yeni sürüm.</returns>
    /// <exception cref="DocumentNotFoundException">Belge yok ya da görülemiyor.</exception>
    public async Task<uint> SaveFileAsync(Guid userId, Guid documentId, uint version, CleanFile file, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(file);
        var doc = await TrackedAsync(userId, documentId, version, advisorOnly: false, ct).ConfigureAwait(false);
        var previous = doc.HasFile ? (doc.ImageId!.Value, doc.FileKind) : ((Guid, FileKind)?)null;
        var fileId = Guid.CreateVersion7(clock.GetUtcNow());
        doc.AttachFile(fileId, file.Kind, clock.GetUtcNow());
        // Her yükleme yeni dosya: kayıt (sürüm denetimi) başarısız olursa yeni dosya silinir, eski kayıt eski
        // dosyayı gösterir. Arada belge onaylanırsa onaylanan dosya değişmez.
        await StoreAsync(doc, file, ct).ConfigureAwait(false);
        if (previous is var (oldId, oldKind)) images.Delete(doc.CompanyId, doc.Id, oldId, oldKind);
        return db.Entry(doc).Property<uint>(CompanyConfiguration.CompanyVersion).CurrentValue;
    }

    /// <summary>
    /// Web'den yüklenen dosyayla yeni taslak açar (alanlar boş; mükellef formda doldurur). Dosya ile kayıt birlikte:
    /// kayıt başarısız olursa dosya silinir.
    /// </summary>
    /// <exception cref="CompanyNotFoundException">Firma görülemiyor.</exception>
    public async Task<Guid> CreateWithFileAsync(Guid userId, Guid companyId, Direction direction, CleanFile file, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(file);
        var companyTaxId = await db.Companies.Where(CompanyAccess.VisibleTo(userId)).Where(c => c.Id == companyId)
            .Select(c => c.TaxId).SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        var data = ReadData(file, direction, companyTaxId, ct, out var source);
        var now = clock.GetUtcNow();
        var doc = Document.Create(companyId, userId, source, data, now);
        doc.AttachFile(Guid.CreateVersion7(now), file.Kind, now);
        db.Documents.Add(doc);
        await StoreAsync(doc, file, ct).ConfigureAwait(false);
        return doc.Id;
    }

    /// <summary>
    /// Dosyadan okunan alanlar; okunamazsa boş taslak (elle girilir). Belgeyi firma kestiyse satış, firmaya
    /// kesildiyse alış: okunan vergi no kullanıcının seçtiği yönden önce gelir.
    /// </summary>
    private ReadResult? ReadFile(CleanFile file, CancellationToken ct) => reader.Read(file, ct) is { IsEmpty: false } read ? read : null;

    private DocumentData ReadData(CleanFile file, Direction direction, string companyTaxId, CancellationToken ct, out DocSource source)
    {
        var read = ReadFile(file, ct);
        if (read is null)
        {
            source = DocSource.Manual;
            var type = file.Kind switch
            {
                FileKind.Xml => DocType.EInvoice,
                FileKind.Pdf => DocType.EArchive,
                _ => direction == Direction.Sale ? DocType.Invoice : DocType.Receipt,
            };
            return new DocumentData(direction, type, null, null, null, null, null, null, null, [], null, Payment.Card, Category.Other,
                [.. Document.UncertainKeys]);
        }
        source = read.Source;
        if (read.PartyTaxId == companyTaxId) direction = Direction.Sale;
        else if (read.BuyerTaxId == companyTaxId) direction = Direction.Purchase;
        return read.ToData(direction, read.Type.IsInvoice() ? Payment.Bank : Payment.Card);
    }

    /// <summary>Dosyayı yazar, sonra kaydı; kayıt başarısız olursa yazılan dosyayı siler.</summary>
    private async Task StoreAsync(Document doc, CleanFile file, CancellationToken ct)
    {
        var fileId = doc.ImageId!.Value;
        await images.SaveAsync(doc.CompanyId, doc.Id, fileId, file.Kind, file.Data, ct).ConfigureAwait(false);
        try
        {
            await SaveAsync(ct).ConfigureAwait(false);
        }
        catch
        {
            images.Delete(doc.CompanyId, doc.Id, fileId, file.Kind);
            throw;
        }
    }

    /// <summary>Görüntü (JPEG/PNG; mobil ve belge sayfası); belge görülemiyorsa ya da görüntüsü yoksa null.</summary>
    public async Task<StoredFile?> ImageAsync(Guid userId, Guid documentId, CancellationToken ct) =>
        await FileAsync(userId, documentId, ct).ConfigureAwait(false) is { Kind: FileKind.Jpeg or FileKind.Png } image ? image : null;

    /// <summary>Eklenen dosya (her tür); belge görülemiyorsa ya da dosyası yoksa null.</summary>
    public async Task<StoredFile?> FileAsync(Guid userId, Guid documentId, CancellationToken ct)
    {
        var doc = await db.Documents.AsNoTracking().Where(d => d.Id == documentId && d.ImageId != null)
            .Select(d => new { d.Id, d.CompanyId, d.ImageId, d.FileKind }).SingleOrDefaultAsync(ct).ConfigureAwait(false);
        if (doc is null) return null;
        var visible = await db.Companies.Where(CompanyAccess.VisibleTo(userId)).AnyAsync(c => c.Id == doc.CompanyId, ct).ConfigureAwait(false);
        if (!visible) return null;
        var data = await images.ReadAsync(doc.CompanyId, doc.Id, doc.ImageId!.Value, doc.FileKind, ct).ConfigureAwait(false);
        return data is null ? null : new StoredFile(data, doc.FileKind);
    }

    /// <summary>Taslağı siler (firmayı gören herkes; gönderilmiş belge silinmez).</summary>
    /// <exception cref="DocumentNotFoundException">Belge yok ya da görülemiyor.</exception>
    public async Task DeleteAsync(Guid userId, Guid documentId, uint version, CancellationToken ct)
    {
        var doc = await TrackedAsync(userId, documentId, version, advisorOnly: false, ct).ConfigureAwait(false);
        doc.EnsureDeletable();
        // Taslağa bağlı istekler aynı işlemde çözülür (yalnız belgeyle yanıtlanan yeniden açılır); FK SetNull yalnız yedek.
        foreach (var request in await db.DocumentRequests.Where(r => r.DocumentId == documentId).ToListAsync(ct).ConfigureAwait(false))
            request.DocumentRemoved();
        db.Documents.Remove(doc);
        await SaveAsync(ct).ConfigureAwait(false);
        if (doc.ImageId is { } image) images.Delete(doc.CompanyId, doc.Id, image, doc.FileKind);   // KVKK: kayıtla birlikte gider
    }

    private async Task<uint> ChangeAsync(Guid userId, Guid documentId, uint version, bool advisorOnly,
        Action<Document, DateTimeOffset> change, CancellationToken ct)
    {
        var doc = await TrackedAsync(userId, documentId, version, advisorOnly, ct).ConfigureAwait(false);
        change(doc, clock.GetUtcNow());
        await SaveAsync(ct).ConfigureAwait(false);
        // Npgsql kaydettikten sonra yeni xmin'i geri okur.
        return db.Entry(doc).Property<uint>(CompanyConfiguration.CompanyVersion).CurrentValue;
    }

    /// <summary>Belgeyi yetki ve sürüm denetimiyle yükler.</summary>
    private async Task<Document> TrackedAsync(Guid userId, Guid documentId, uint version, bool advisorOnly, CancellationToken ct)
    {
        var doc = await db.Documents.SingleOrDefaultAsync(d => d.Id == documentId, ct).ConfigureAwait(false)
            ?? throw new DocumentNotFoundException();
        var allowed = advisorOnly
            ? await AdvisorCompanyAsync(userId, doc.CompanyId, ct).ConfigureAwait(false) is not null
            : await db.Companies.Where(CompanyAccess.VisibleTo(userId)).AnyAsync(c => c.Id == doc.CompanyId, ct).ConfigureAwait(false);
        if (!allowed) throw new DocumentNotFoundException();

        // Kullanıcı eski sayfaya bakarak karar veriyorsa (arada başkası karar verdi) önce bunu söyle;
        // okuma ile yazma arasındaki yarışı da xmin yakalar.
        var stored = db.Entry(doc).Property<uint>(CompanyConfiguration.CompanyVersion);
        if (stored.CurrentValue != version) throw Changed();
        stored.OriginalValue = version;
        return doc;
    }

    private async Task EnsureVisibleAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        var visible = await db.Companies.Where(CompanyAccess.VisibleTo(userId)).AnyAsync(c => c.Id == companyId, ct).ConfigureAwait(false);
        if (!visible) throw new CompanyNotFoundException();
    }

    /// <summary>Kullanıcının müşavir olarak gördüğü firma; değilse null.</summary>
    private Task<CompanyWithRole?> AdvisorCompanyAsync(Guid userId, Guid companyId, CancellationToken ct) =>
        db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .SingleOrDefaultAsync(ct);

    /// <summary>
    /// Mükerrer denetimi için firmadaki diğer belgeler: yalnız aynı ETTN'li ya da aynı tarihli olanlar
    /// (mükerrer anahtarı bunlardan oluşur; yıllarca birikmiş belgenin hepsi yüklenmez). Reddedilenler sayılmaz.
    /// </summary>
    private async Task<List<Document>> DuplicateCandidatesAsync(Guid companyId, IReadOnlyCollection<Document> docs, CancellationToken ct)
    {
        var ettns = docs.Where(d => !string.IsNullOrEmpty(d.Ettn)).Select(d => d.Ettn!).Distinct().ToList();
        var dates = docs.Where(d => d.Date is not null).Select(d => d.Date!.Value).Distinct().ToList();
        if (ettns.Count == 0 && dates.Count == 0) return [];

        return await db.Documents.AsNoTracking()
            .Where(d => d.CompanyId == companyId && d.Status != DocStatus.Rejected
                && ((d.Ettn != null && ettns.Contains(d.Ettn)) || (d.Date != null && dates.Contains(d.Date.Value))))
            .ToListAsync(ct).ConfigureAwait(false);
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
        catch (DbUpdateException ex) when (ex.InnerException is Npgsql.PostgresException { SqlState: Npgsql.PostgresErrorCodes.UniqueViolation })
        {
            // Aynı istek kimliğiyle eşzamanlı iki ekleme: ikincisi tekrar denerse var olanı bulur.
            throw new DomainException("Bu belge zaten gönderiliyor; birazdan listeyi yenileyin.");
        }
    }

    private static DomainException Changed() =>
        new("Belge bu arada başka biri tarafından değiştirildi. Sayfayı yenileyip tekrar deneyin.");
}

/// <summary>Belge yok, görülemiyor ya da işlem yetkisi yok; ayırt edilmez (404).</summary>
public sealed class DocumentNotFoundException() : Exception("Belge bulunamadı.");
