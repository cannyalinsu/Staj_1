using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Banking;
using Mizan.Domain.Books;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Books;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Banking;

public sealed record BankLineRow(
    Guid Id, uint Version, DateOnly Date, string Description, decimal Amount, decimal? Balance, string Account,
    BankLineStatus Status, BankSuggestion Suggestion, string? CounterAccount, Guid? ManualEntryId, bool Locked);

public sealed record BankStatementRow(
    Guid Id, string Account, string FileName, DateOnly? FirstDate, DateOnly? LastDate, int LineCount, int Posted, DateTimeOffset ImportedAt);

/// <param name="Count">Bu durumdaki hareket sayısı (listede en çok <see cref="BankService.PageSize"/>).</param>
public sealed record BankOverview(
    string CompanyName, DateOnly? LockedThrough, IReadOnlyList<BankStatementRow> Statements, IReadOnlyList<BankLineRow> Lines,
    int Count, string DefaultAccount);

public sealed record BankImportResult(int Added, int Duplicates, IReadOnlyList<StatementProblem> Problems);

/// <param name="Account">Müşavirin yazdığı karşı hesap; boşsa öneri.</param>
public sealed record BankPostItem(Guid LineId, uint Version, string? Account);

public sealed record BankActionResult(int Done, IReadOnlyList<string> Problems);

/// <summary>
/// Banka ekstresi: yükleme, karşı hesap önerisi, elle fişe dönüştürme, yoksayma. Yalnız firmanın müşavirleri (büro sahibi
/// ve atanmış çalışan); mükellef ve yabancı için firma "yok". Fiş kuralları (dönem kilidi, fiş sınırı) elle fişle aynı.
/// </summary>
public sealed class BankService(MizanDbContext db, TimeProvider clock)
{
    /// <summary>Listede bir seferde gösterilen ve işlenen hareket (form alanı sınırı).</summary>
    public const int PageSize = 100;

    /// <summary>Bir firmada en çok hareket.</summary>
    public const int MaxPerCompany = 200_000;

    /// <summary>"Önceki işleme" önerisi için bakılan son işlenmiş hareket sayısı.</summary>
    private const int LearnFrom = 3_000;

    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);

    /// <summary>Aynı anda en çok iki ekstre okuması (işlemci ve bellek); sıra gelmezse yükleme reddedilir.</summary>
    private static readonly SemaphoreSlim ReadGate = new(2, 2);

    internal static readonly TimeSpan ReadWait = TimeSpan.FromSeconds(5);

    /// <summary>Firmanın ekstreleri ve verilen durumdaki hareketleri; kişi müşavir değilse null.</summary>
    public async Task<BankOverview?> OverviewAsync(Guid userId, Guid companyId, BankLineStatus status, CancellationToken ct)
    {
        var company = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false);
        if (company is null) return null;

        var statements = await db.BankStatements.AsNoTracking()
            .Where(s => s.CompanyId == companyId)
            .OrderByDescending(s => s.ImportedAt)
            .Take(50)
            .Select(s => new BankStatementRow(s.Id, s.Account, s.FileName, s.FirstDate, s.LastDate, s.LineCount,
                db.BankLines.Count(l => l.StatementId == s.Id && l.Status == BankLineStatus.Posted), s.ImportedAt))
            .ToListAsync(ct).ConfigureAwait(false);

        var count = await db.BankLines.CountAsync(l => l.CompanyId == companyId && l.Status == status, ct).ConfigureAwait(false);
        List<BankLineRow> rows;
        if (status == BankLineStatus.Pending)
        {
            var lines = await PendingAsync(companyId, tracked: false, ct).ConfigureAwait(false);
            var suggestions = await SuggestAsync(companyId, lines, ct).ConfigureAwait(false);
            rows = [.. lines.Select((l, i) => Row(l.Line, l.Version, suggestions[i], company))];
        }
        else
        {
            var lines = await db.BankLines.AsNoTracking()
                .Where(l => l.CompanyId == companyId && l.Status == status)
                .OrderByDescending(l => l.Date).ThenByDescending(l => l.Row)
                .Take(PageSize)
                .Select(l => new { Line = l, Version = EF.Property<uint>(l, CompanyConfiguration.CompanyVersion) })
                .ToListAsync(ct).ConfigureAwait(false);
            rows = [.. lines.Select(l => Row(l.Line, l.Version, BankSuggestion.Empty, company))];
        }
        var account = statements.Count > 0 ? statements[0].Account : "102.01";
        return new(company.Name, company.LockedThrough, statements, rows, count, account);
    }

    /// <summary>Ekstre dosyasını okur ve yeni hareketleri ekler (daha önce yüklenmiş hareketler atlanır).</summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">Dosya okunamadı, hesap geçersiz ya da hareket yok.</exception>
    public async Task<BankImportResult> ImportAsync(Guid userId, Guid companyId, string account, string fileName, byte[] data, CancellationToken ct)
    {
        _ = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        var now = clock.GetUtcNow();
        var statement = BankStatement.Create(companyId, account, fileName, userId, now);
        var parsed = await ParseAsync(data, ct).ConfigureAwait(false);
        if (parsed.Rows.Count == 0)
        {
            var first = parsed.Problems.Count > 0 ? $" İlk sorun: {parsed.Problems[0].Number}. satır, {parsed.Problems[0].Reason}." : "";
            throw new DomainException("Ekstrede hareket bulunamadı." + first);
        }

        var lines = BankLine.FromStatement(statement, parsed.Rows, now);
        var prints = lines.Select(l => l.Fingerprint).ToList();
        var existing = (await db.BankLines.AsNoTracking()
            .Where(l => l.CompanyId == companyId && prints.Contains(l.Fingerprint))
            .Select(l => l.Fingerprint)
            .ToListAsync(ct).ConfigureAwait(false)).ToHashSet(StringComparer.Ordinal);
        var fresh = lines.Where(l => !existing.Contains(l.Fingerprint)).ToList();
        if (fresh.Count == 0) return new(0, lines.Count, parsed.Problems);

        var total = await db.BankLines.CountAsync(l => l.CompanyId == companyId, ct).ConfigureAwait(false);
        if (total + fresh.Count > MaxPerCompany)
            throw new DomainException($"Bir firmada en çok {MaxPerCompany:N0} banka hareketi olabilir.");

        statement.SetLines(fresh);
        db.BankStatements.Add(statement);
        db.BankLines.AddRange(fresh);
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException)
        {
            throw new DomainException("Aynı ekstre bu arada başka biri tarafından yüklendi. Sayfayı yenileyip tekrar deneyin.");
        }
        return new(fresh.Count, lines.Count - fresh.Count, parsed.Problems);
    }

    /// <summary>
    /// Seçilen bekleyen hareketleri elle fişe dönüştürür. Sorunlu satırlar (kilitli dönem, hesap yok ya da geçersiz,
    /// bu arada değişmiş) atlanır ve bildirilir; diğerleri tek işlemde kaydedilir.
    /// </summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">Fiş sınırı aşıldı ya da kayıt sırasında başkası değiştirdi.</exception>
    public async Task<BankActionResult> PostAsync(Guid userId, Guid companyId, IReadOnlyList<BankPostItem> items, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(items);
        _ = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        var lockedThrough = await PeriodGuard.HoldAsync(db, companyId, ct).ConfigureAwait(false);
        var lines = await PendingAsync(companyId, tracked: true, ct).ConfigureAwait(false);
        var suggestions = await SuggestAsync(companyId, lines, ct).ConfigureAwait(false);
        var entries = await db.ManualEntries.CountAsync(e => e.CompanyId == companyId, ct).ConfigureAwait(false);
        if (entries + items.Count > JournalService.MaxPerCompany)
            throw new DomainException($"Bu firmada {JournalService.MaxPerCompany:N0} fiş sınırı aşılır.");

        var now = clock.GetUtcNow();
        var problems = new List<string>();
        var done = 0;
        foreach (var item in items.DistinctBy(i => i.LineId))
        {
            var at = lines.FindIndex(l => l.Line.Id == item.LineId);
            if (at < 0 || lines[at].Version != item.Version)
            {
                problems.Add("Bir hareket bu arada işlenmiş ya da değişmiş; listeyi yenileyin.");
                continue;
            }
            var line = lines[at].Line;
            var suggestion = suggestions[at];
            if (PeriodGuard.IsLocked(lockedThrough, line.Date))
            {
                problems.Add($"{Label(line)}: dönem kilitli.");
                continue;
            }
            var account = string.IsNullOrWhiteSpace(item.Account) ? suggestion.Account : item.Account.Trim();
            if (account is null)
            {
                problems.Add($"{Label(line)}: karşı hesap yazılmadı.");
                continue;
            }
            try
            {
                var entry = ManualEntry.Create(companyId, line.Date, line.Description, line.Lines(account), userId, now);
                var document = suggestion.Kind == SuggestionKind.Document && suggestion.Account == account ? suggestion.DocumentId : null;
                line.MarkPosted(entry.Id, account, document, now);
                db.ManualEntries.Add(entry);
                done++;
            }
            catch (DomainException ex)
            {
                problems.Add($"{Label(line)}: {ex.Message}");
            }
        }
        await SaveAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return new(done, problems);
    }

    /// <summary>Seçilen bekleyen hareketleri yoksayar (deftere girmez). Belge zaten 102'ye kayıtlıysa belgeye bağlanır.</summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    public async Task<BankActionResult> IgnoreAsync(Guid userId, Guid companyId, IReadOnlyList<BankPostItem> items, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(items);
        _ = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        var lines = await PendingAsync(companyId, tracked: true, ct).ConfigureAwait(false);
        var suggestions = await SuggestAsync(companyId, lines, ct).ConfigureAwait(false);
        var now = clock.GetUtcNow();
        var problems = new List<string>();
        var done = 0;
        foreach (var item in items.DistinctBy(i => i.LineId))
        {
            var at = lines.FindIndex(l => l.Line.Id == item.LineId);
            if (at < 0 || lines[at].Version != item.Version)
            {
                problems.Add("Bir hareket bu arada işlenmiş ya da değişmiş; listeyi yenileyin.");
                continue;
            }
            var suggestion = suggestions[at];
            lines[at].Line.Ignore(suggestion.Kind == SuggestionKind.AlreadyPosted ? suggestion.DocumentId : null, now);
            done++;
        }
        await SaveAsync(ct).ConfigureAwait(false);
        return new(done, problems);
    }

    /// <summary>Yoksayılan hareketleri yeniden bekleyene alır.</summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    public async Task<BankActionResult> RestoreAsync(Guid userId, Guid companyId, IReadOnlyList<BankPostItem> items, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(items);
        _ = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        var ids = items.Select(i => i.LineId).Distinct().Take(PageSize).ToList();
        var lines = await db.BankLines
            .Where(l => l.CompanyId == companyId && l.Status == BankLineStatus.Ignored && ids.Contains(l.Id))
            .ToListAsync(ct).ConfigureAwait(false);
        var now = clock.GetUtcNow();
        var problems = new List<string>();
        var done = 0;
        foreach (var item in items.DistinctBy(i => i.LineId))
        {
            var line = lines.Find(l => l.Id == item.LineId);
            var version = line is null ? null : db.Entry(line).Property<uint>(CompanyConfiguration.CompanyVersion);
            if (line is null || version!.CurrentValue != item.Version)
            {
                problems.Add("Bir hareket bu arada değişmiş; listeyi yenileyin.");
                continue;
            }
            line.Reopen(now);
            done++;
        }
        await SaveAsync(ct).ConfigureAwait(false);
        return new(done, problems);
    }

    /// <summary>Ekstreyi ve hareketlerini siler; işlenmiş hareketi varsa silinmez (önce fişleri silinmeli).</summary>
    /// <exception cref="CompanyNotFoundException">Firma ya da ekstre yok, ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">İşlenmiş hareketi var.</exception>
    public async Task DeleteStatementAsync(Guid userId, Guid companyId, Guid statementId, CancellationToken ct)
    {
        _ = await AdvisorCompanyAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        var statement = await db.BankStatements.SingleOrDefaultAsync(s => s.Id == statementId && s.CompanyId == companyId, ct)
            .ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        // Satırlar sürümleriyle (xmin) izlenip tek tek silinir: bu arada biri hareketi işlerse silme
        // DbUpdateConcurrencyException verir (yoksa basamaklı silme işlenmiş hareketi fişsiz bırakırdı).
        var lines = await db.BankLines.Where(l => l.StatementId == statementId && l.CompanyId == companyId)
            .ToListAsync(ct).ConfigureAwait(false);
        if (lines.Exists(l => l.Status == BankLineStatus.Posted))
            throw new DomainException("İşlenmiş hareketi olan ekstre silinemez; önce o hareketlerin fişlerini silin.");
        db.BankLines.RemoveRange(lines);
        db.BankStatements.Remove(statement);
        await SaveAsync(ct).ConfigureAwait(false);
    }

    private sealed record LineWithVersion(BankLine Line, uint Version);

    /// <exception cref="DomainException">Dosya okunamadı ya da sunucu meşgul.</exception>
    private static async Task<StatementParse> ParseAsync(byte[] data, CancellationToken ct)
    {
        if (!await ReadGate.WaitAsync(ReadWait, ct).ConfigureAwait(false))
            throw new DomainException("Şu anda başka ekstreler okunuyor. Biraz sonra tekrar deneyin.");
        try
        {
            return StatementTable.Parse(StatementFile.Read(data, ct));
        }
        finally
        {
            ReadGate.Release();
        }
    }

    /// <summary>Listede gösterilen bekleyenler: en eski önce, en çok <see cref="PageSize"/>. Öneri sırası buna bağlı.</summary>
    private async Task<List<LineWithVersion>> PendingAsync(Guid companyId, bool tracked, CancellationToken ct)
    {
        var query = db.BankLines.Where(l => l.CompanyId == companyId && l.Status == BankLineStatus.Pending);
        if (!tracked) query = query.AsNoTracking();
        var lines = await query.OrderBy(l => l.Date).ThenBy(l => l.Row).ThenBy(l => l.Id)
            .Take(PageSize)
            .ToListAsync(ct).ConfigureAwait(false);
        // xmin izlenen varlıkta Entry'den, izlenmeyende ayrı sorguyla okunur.
        if (tracked) return [.. lines.Select(l => new LineWithVersion(l, db.Entry(l).Property<uint>(CompanyConfiguration.CompanyVersion).CurrentValue))];
        var ids = lines.Select(l => l.Id).ToList();
        var versions = await db.BankLines.AsNoTracking().Where(l => ids.Contains(l.Id))
            .Select(l => new { l.Id, Version = EF.Property<uint>(l, CompanyConfiguration.CompanyVersion) })
            .ToDictionaryAsync(x => x.Id, x => x.Version, ct).ConfigureAwait(false);
        return [.. lines.Select(l => new LineWithVersion(l, versions.GetValueOrDefault(l.Id)))];
    }

    private async Task<List<BankSuggestion>> SuggestAsync(Guid companyId, List<LineWithVersion> lines, CancellationToken ct)
    {
        if (lines.Count == 0) return [];
        var from = lines.Min(l => l.Line.Date).AddDays(-BankMatcher.DaysAfter);
        var to = lines.Max(l => l.Line.Date).AddDays(BankMatcher.DaysBefore);
        var docs = await db.Documents.AsNoTracking()
            .Where(d => d.CompanyId == companyId && d.Status != DocStatus.Draft && d.Status != DocStatus.Rejected
                && (d.Payment == Payment.Bank || d.Payment == Payment.Credit) && d.Total != null
                && (d.Date == null || (d.Date >= from && d.Date <= to))
                && !db.BankLines.Any(l => l.CompanyId == companyId && l.DocumentId == d.Id))
            .OrderBy(d => d.Date).ThenBy(d => d.CreatedAt)
            .Take(20_000)
            .Select(d => new { d.Id, d.Date, d.CreatedAt, d.Total, d.Direction, d.Payment, d.PartyName, d.PartyTaxId, d.Number })
            .ToListAsync(ct).ConfigureAwait(false);
        var candidates = docs.Select(d => new DocumentCandidate(
            d.Id, d.Date ?? DateOnly.FromDateTime(d.CreatedAt.ToOffset(TurkeyOffset).DateTime), d.Total!.Value,
            d.Direction == Direction.Sale, d.Payment, d.PartyName, d.PartyTaxId, d.Number));

        var history = await db.BankLines.AsNoTracking()
            .Where(l => l.CompanyId == companyId && l.Status == BankLineStatus.Posted && l.CounterAccount != null)
            .OrderByDescending(l => l.UpdatedAt)
            .Take(LearnFrom)
            .Select(l => new { l.Description, l.CounterAccount })
            .ToListAsync(ct).ConfigureAwait(false);
        var learned = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var h in history)
        {
            var stem = BankMatcher.Stem(h.Description);
            if (stem.Length > 0) learned.TryAdd(stem, h.CounterAccount!);
        }

        var matcher = new BankMatcher(candidates, learned);
        return [.. lines.Select(l => matcher.Suggest(l.Line.Date, l.Line.Description, l.Line.Amount))];
    }

    private static BankLineRow Row(BankLine l, uint version, BankSuggestion suggestion, CompanyInfo company) =>
        new(l.Id, version, l.Date, l.Description, l.Amount, l.Balance, l.Account, l.Status, suggestion, l.CounterAccount,
            l.ManualEntryId, company.IsLocked(l.Date));

    private static string Label(BankLine l)
    {
        var text = l.Description.Length <= 40 ? l.Description : l.Description[..40] + "…";
        return $"{l.Date.ToString("dd.MM.yyyy", CultureInfo.InvariantCulture)} {text}";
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

    private async Task SaveAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateConcurrencyException)
        {
            throw new DomainException("Kayıt bu arada başka biri tarafından değiştirildi. Sayfayı yenileyip tekrar deneyin.");
        }
    }
}
