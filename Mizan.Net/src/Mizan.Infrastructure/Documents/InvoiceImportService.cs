using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Documents;

/// <summary>Toplu yüklemeye verilen dosya (XML ya da zip); akış her dosya için bir kez açılır.</summary>
public sealed record ImportFile(string? Name, Func<Stream> Open);

/// <summary>Alınmayan dosya ve nedeni.</summary>
public sealed record ImportProblem(string File, string Message);

/// <summary>Toplu yükleme sonucu. Sorunların yalnız ilk <see cref="ProblemLimit"/> tanesi listelenir.</summary>
public sealed record InvoiceImportResult(
    int Sales, int Purchases, int Duplicates, int Skipped, bool Truncated, IReadOnlyList<ImportProblem> Problems, int ProblemCount)
{
    public const int ProblemLimit = 100;

    public int Added => Sales + Purchases;
}

/// <summary>
/// Toplu e-Fatura yüklemesi (firmayı gören herkes): her UBL-TR XML'i okunur, firmanın vergi numarasına göre satış ya
/// da alış olur ve doğrudan müşavirin kuyruğuna gider (imzalı XML; mükellefin kontrol edeceği okuma yok). Firmanın
/// tarafı olmadığı fatura, okunamayan XML ve daha önce yüklenmiş fatura (ETTN ya da VKN + no + tarih; reddedilen
/// sayılmaz) alınmaz. Her fatura ayrı kaydedilir: biri reddedilince diğerleri yine yüklenir.
/// </summary>
public sealed class InvoiceImportService(MizanDbContext db, TimeProvider clock, IDocumentImages images)
{
    /// <summary>
    /// Sunucuda aynı anda en çok iki toplu yükleme: her biri yüzlerce XML ayrıştırır ve zip açar (bellek, işlemci).
    /// Tek belge okumasının kapısından ayrı; sıra gelmezse yükleme reddedilir.
    /// </summary>
    private static readonly SemaphoreSlim Gate = new(2, 2);

    internal static readonly TimeSpan GateWait = TimeSpan.FromSeconds(10);

    /// <summary>Firma başına toplu yükleme kilidinin sınıfı (pg_advisory_xact_lock iki sayılı biçim).</summary>
    private const int LockClass = 0x4D5A_0001;

    /// <exception cref="CompanyNotFoundException">Firma görülemiyor.</exception>
    /// <exception cref="DomainException">Dosya seçilmedi, çok fazla dosya ya da sunucu yoğun.</exception>
    public async Task<InvoiceImportResult> ImportAsync(Guid userId, Guid companyId, IReadOnlyCollection<ImportFile> files, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(files);
        if (files.Count == 0) throw new DomainException("Dosya seçin.");
        if (files.Count > InvoiceBatch.MaxFiles) throw new DomainException($"Bir seferde en çok {InvoiceBatch.MaxFiles} dosya seçilebilir.");
        var taxId = await db.Companies.AsNoTracking().Where(CompanyAccess.VisibleTo(userId)).Where(c => c.Id == companyId)
            .Select(c => c.TaxId).SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();

        if (!await Gate.WaitAsync(GateWait, ct).ConfigureAwait(false))
            throw new DomainException("Şu anda başka toplu yüklemeler sürüyor; biraz sonra yeniden deneyin.");
        try
        {
            return await ImportFilesAsync(userId, companyId, taxId, files, ct).ConfigureAwait(false);
        }
        finally
        {
            Gate.Release();
        }
    }

    private async Task<InvoiceImportResult> ImportFilesAsync(Guid userId, Guid companyId, string taxId, IReadOnlyCollection<ImportFile> files, CancellationToken ct)
    {

        var batch = new InvoiceBatch();
        var seen = new HashSet<string>(StringComparer.Ordinal);
        var problems = new List<ImportProblem>();
        int sales = 0, purchases = 0, duplicates = 0, problemCount = 0;

        void Problem(string file, string message)
        {
            problemCount++;
            if (problems.Count < InvoiceImportResult.ProblemLimit) problems.Add(new ImportProblem(file, message));
        }

        foreach (var file in files)
        {
            if (batch.Truncated) break;
            var stream = file.Open();
            await using (stream.ConfigureAwait(false))
            {
                foreach (var item in batch.Expand(file.Name, stream, ct))
                {
                    if (item.Error is not null)
                    {
                        Problem(item.Name, item.Error);
                        continue;
                    }
                    var (outcome, message) = await ImportOneAsync(userId, companyId, taxId, item.Data!, seen, ct).ConfigureAwait(false);
                    switch (outcome)
                    {
                        case Outcome.Sale: sales++; break;
                        case Outcome.Purchase: purchases++; break;
                        case Outcome.Duplicate: duplicates++; break;
                        default: Problem(item.Name, message!); break;
                    }
                }
            }
        }
        return new InvoiceImportResult(sales, purchases, duplicates, batch.Skipped, batch.Truncated, problems, problemCount);
    }

    private enum Outcome
    {
        Sale,
        Purchase,
        Duplicate,
        Failed,
    }

    private async Task<(Outcome, string?)> ImportOneAsync(Guid userId, Guid companyId, string taxId, byte[] data, HashSet<string> seen, CancellationToken ct)
    {
        CleanFile file;
        Document doc;
        Direction direction;
        try
        {
            file = DocumentFile.Read("fatura.xml", data);
            var read = UblReader.Read(file.Data);
            if (read is null || read.IsEmpty) return (Outcome.Failed, "Fatura okunamadı.");
            // Satıcı firmaysa satış, alıcı firmaysa alış; ikisi de değilse fatura bu firmanın değil.
            if (read.PartyTaxId == taxId) direction = Direction.Sale;
            else if (read.BuyerTaxId == taxId) direction = Direction.Purchase;
            else return (Outcome.Failed, "Fatura bu firmanın değil: satıcı ya da alıcı vergi numarası firmanınkiyle aynı değil.");
            doc = Document.Create(companyId, userId, DocSource.Xml, read.ToData(direction, Payment.Bank), clock.GetUtcNow());
        }
        catch (DomainException e)
        {
            return (Outcome.Failed, e.Message);
        }

        var key = DocumentChecks.DupKey(doc);
        if (key is not null && seen.Contains(key)) return (Outcome.Duplicate, null);

        // Denetim ve kayıt tek işlemde, firma başına kilitle: aynı firmaya aynı anda iki toplu yükleme aynı faturayı
        // iki kez yazmasın. Kilit yalnız toplu yüklemeleri sıraya koyar (firma satırına dokunmaz), fatura başına kısa.
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        await db.Database.ExecuteSqlAsync(
            $"SELECT pg_advisory_xact_lock({LockClass}, hashtext({companyId.ToString()}))", ct).ConfigureAwait(false);
        if (key is not null && await ExistsAsync(doc, key, ct).ConfigureAwait(false))
            return (Outcome.Duplicate, null);

        var now = clock.GetUtcNow();
        doc.Submit();
        var fileId = Guid.CreateVersion7(now);
        doc.AttachFile(fileId, FileKind.Xml, now);
        db.Documents.Add(doc);
        await images.SaveAsync(companyId, doc.Id, fileId, FileKind.Xml, file.Data, ct).ConfigureAwait(false);
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
            await tx.CommitAsync(ct).ConfigureAwait(false);
        }
        catch
        {
            images.Delete(companyId, doc.Id, fileId, FileKind.Xml);
            throw;
        }
        finally
        {
            // Yüzlerce belge izlenmesin (her kayıtta hepsi taranır); kaydedilemeyen de bir sonrakiyle yeniden denenmez.
            db.ChangeTracker.Clear();
        }
        if (key is not null) seen.Add(key);
        return (direction == Direction.Sale ? Outcome.Sale : Outcome.Purchase, null);
    }

    /// <summary>Firmada aynı faturanın (reddedilmemiş) kaydı var mı: aynı ETTN ya da aynı tarih ve numara.</summary>
    private async Task<bool> ExistsAsync(Document doc, string key, CancellationToken ct)
    {
        // DupKey ETTN'yi küçük harfle karşılaştırır; kayıtta büyük ya da küçük yazılmış olabilir.
        string[] ettns = doc.Ettn is { } e ? [e, e.ToLowerInvariant(), e.ToUpperInvariant()] : [];
        var candidates = await db.Documents.AsNoTracking()
            .Where(d => d.CompanyId == doc.CompanyId && d.Status != DocStatus.Rejected
                && ((d.Ettn != null && ettns.Contains(d.Ettn))
                    || (d.Date != null && d.Date == doc.Date && d.Number == doc.Number)))
            .Take(50)
            .ToListAsync(ct).ConfigureAwait(false);
        return candidates.Any(c => DocumentChecks.DupKey(c) == key);
    }
}
