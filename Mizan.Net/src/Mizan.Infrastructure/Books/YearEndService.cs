using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Books;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Books;

/// <summary>Kapanışın ürettiği fiş (listede bağlantı).</summary>
public sealed record YearEndRow(Guid Id, ManualKind Kind, DateOnly Date, string Description, decimal Total);

/// <summary>
/// Bir yılın dönem sonu durumu. Kapatılmışsa <see cref="Entries"/> dolu, <see cref="Stale"/> kapanıştan sonra bakiyesi
/// sıfırlanmayan hesaplar (kayıt sonradan değişmiş). Kapatılmamışsa <see cref="Blocker"/> kapatmayı engelleyen neden,
/// <see cref="Plan"/> önizleme (ya da <see cref="PlanError"/>). <see cref="Stock"/>: kapanış öncesi 153 bakiyesi.
/// </summary>
public sealed record YearEndStatus(
    int Year, string CompanyName, BookType BookType, DateOnly? LockedThrough, bool IsOwner,
    IReadOnlyList<YearEndRow> Entries, IReadOnlyList<TrialRow> Stale, string? Blocker,
    YearEndPlan? Plan, string? PlanError, decimal Stock, int Unreadable)
{
    public bool Closed => Entries.Count > 0;
}

/// <summary>
/// Dönem sonu: yıl sonu kapanışı (yansıtma, 690, 590/591 devri, kapanış ve açılış fişi; <see cref="YearEnd"/>) ve kur
/// değerlemesi (<see cref="Revaluation"/>). Kapanışı yalnız büro sahibi yapar ve geri alır; kapanış yılı 31.12'ye kadar
/// kilitler, kapatılmış yılın kilidi geri çekilmez (<see cref="JournalService.SetLockAsync"/>). Yıllar sırayla kapanır:
/// önceki yılda kayıt varsa önce o kapanır. Kur değerlemesini firmanın müşavirleri yapar; sonuç sıradan elle fiştir.
/// </summary>
public sealed class YearEndService(MizanDbContext db, BooksService books, TimeProvider clock)
{
    private static readonly PostingConfig Config = new();

    /// <summary>Defterin başı: kümülatif bakiye (açılış fişi olmayan ilk yıllar dahil) buradan hesaplanır.</summary>
    private static readonly DateOnly Start = new(2000, 1, 1);

    /// <summary>Yılın dönem sonu durumu ve (kapatılmamışsa) verilen girdilerle önizleme. Kişi firmanın müşaviri değilse null.</summary>
    /// <exception cref="DomainException">Belge sınırı aşıldı ya da sunucu meşgul.</exception>
    public async Task<YearEndStatus?> StatusAsync(Guid userId, Guid companyId, int year, YearEndOptions? options, CancellationToken ct)
    {
        ValidYear(year);
        var role = await RoleAsync(userId, companyId, ct).ConfigureAwait(false);
        if (role is null) return null;
        var entries = await EntriesAsync(companyId, year, ct).ConfigureAwait(false);
        var closedYears = await ClosedYearsAsync(companyId, ct).ConfigureAwait(false);
        YearEndStatus? status = null;
        var data = await books.LoadAsync(userId, companyId, ct,
            d => status = Compute(d, year, options, entries, closedYears, role == CompanyRole.OfficeOwner)).ConfigureAwait(false);
        return data is null ? null : status;
    }

    /// <summary>Yılı kapatır: fişleri yazar, dönemi 31.12'ye kadar kilitler. Yalnız büro sahibi.</summary>
    /// <returns>Yazılan fiş sayısı.</returns>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">Kişi büro sahibi değil, yıl kapatılamaz (önceki yıl açık, kilitli, bitmedi) ya da girdi geçersiz.</exception>
    public async Task<int> CloseAsync(Guid userId, Guid companyId, int year, YearEndOptions? options, CancellationToken ct)
    {
        ValidYear(year);
        await EnsureOwnerAsync(userId, companyId, ct).ConfigureAwait(false);
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        await PeriodGuard.ExclusiveAsync(db, companyId, ct).ConfigureAwait(false);

        var entries = await EntriesAsync(companyId, year, ct).ConfigureAwait(false);
        if (entries.Count > 0) throw new DomainException($"{year} yılı zaten kapatıldı.");
        var closedYears = await ClosedYearsAsync(companyId, ct).ConfigureAwait(false);
        YearEndStatus? computed = null;
        _ = await books.LoadAsync(userId, companyId, ct, d => computed = Compute(d, year, options, entries, closedYears, true))
            .ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        var status = computed!;
        if (status.Blocker is not null) throw new DomainException(status.Blocker);
        if (status.Plan is not { } plan) throw new DomainException(status.PlanError ?? "Kapanış hesaplanamadı.");
        if (await db.ManualEntries.CountAsync(e => e.CompanyId == companyId, ct).ConfigureAwait(false) + plan.Entries.Count > JournalService.MaxPerCompany)
            throw new DomainException($"Bu firmada {JournalService.MaxPerCompany:N0} fiş sınırı aşılır; kapanış yazılamaz.");

        // Aynı anda yazılan fişlerin sırası eklenme anıyla korunur (defter aynı günü eklenme sırasıyla gösterir).
        var now = clock.GetUtcNow();
        for (var i = 0; i < plan.Entries.Count; i++)
        {
            var e = plan.Entries[i];
            db.ManualEntries.Add(ManualEntry.CreateSystem(e.Kind, companyId, e.Date, e.Description, e.Lines, userId, now.AddMilliseconds(i)));
        }
        var company = await db.Companies.SingleAsync(c => c.Id == companyId, ct).ConfigureAwait(false);
        company.LockThrough(YearEnd.ClosingDate(year));
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return plan.Entries.Count;
    }

    /// <summary>
    /// Kapanışı geri alır: yılın kapanış fişleri ve ertesi yılın açılış fişi silinir; kilit 31.12'deyse 30.11'e çekilir
    /// (Aralık açılır). Yalnız büro sahibi; yalnız son kapatılan yıl ve kilit 31.12'yi geçmiyorsa.
    /// </summary>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">Kişi büro sahibi değil, yıl kapatılmamış, sonraki yıl kapatılmış ya da kilit ertesi yıla geçmiş.</exception>
    public async Task UndoAsync(Guid userId, Guid companyId, int year, CancellationToken ct)
    {
        ValidYear(year);
        await EnsureOwnerAsync(userId, companyId, ct).ConfigureAwait(false);
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        await PeriodGuard.ExclusiveAsync(db, companyId, ct).ConfigureAwait(false);

        var closing = YearEnd.ClosingDate(year);
        var opening = YearEnd.OpeningDate(year);
        var entries = await db.ManualEntries
            .Where(e => e.CompanyId == companyId
                && (((e.Kind == ManualKind.YearEnd || e.Kind == ManualKind.Closing) && e.Date == closing)
                    || (e.Kind == ManualKind.Opening && e.Date == opening)))
            .ToListAsync(ct).ConfigureAwait(false);
        if (!entries.Any(e => e.Kind != ManualKind.Opening)) throw new DomainException($"{year} yılı kapatılmamış.");
        var last = await JournalService.LastClosingAsync(db, companyId, ct).ConfigureAwait(false);
        if (last is { } l && l > closing) throw new DomainException($"Önce {l.Year} yılının kapanışını geri alın.");

        var company = await db.Companies.SingleAsync(c => c.Id == companyId, ct).ConfigureAwait(false);
        if (company.LockedThrough is { } through && through > closing)
            throw new DomainException($"Dönem {Text(through)} tarihine kadar kilitli; önce kilidi {Text(closing)} tarihine çekin.");
        db.ManualEntries.RemoveRange(entries);
        if (company.LockedThrough == closing) company.LockThrough(new DateOnly(year, 11, 30));
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
    }

    /// <summary>
    /// Kur değerlemesi fişini yazar (sıradan elle fiş): hesapların <paramref name="date"/> günündeki defter bakiyesi
    /// değerlenmiş tutarla karşılaştırılır. Firmanın müşavirleri; tarih kilitli dönemde olamaz.
    /// </summary>
    /// <returns>Fişin kimliği.</returns>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kişi müşaviri değil.</exception>
    /// <exception cref="DomainException">Satır geçersiz, fark yok ya da tarih kilitli.</exception>
    public async Task<Guid> RevalueAsync(Guid userId, Guid companyId, DateOnly date, IReadOnlyList<FxItem> items, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(items);
        if (date < Start || date.Year > 2100) throw new DomainException("Değerleme tarihi geçersiz.");
        _ = await RoleAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        await using var tx = await db.Database.BeginTransactionAsync(ct).ConfigureAwait(false);
        if (await PeriodGuard.HoldAsync(db, companyId, ct).ConfigureAwait(false) is { } through && date <= through)
            throw DocumentService.LockedPeriod(through);
        if (await db.ManualEntries.CountAsync(e => e.CompanyId == companyId, ct).ConfigureAwait(false) >= JournalService.MaxPerCompany)
            throw new DomainException($"Bu firmada {JournalService.MaxPerCompany:N0} fiş var; daha fazlası eklenemez.");

        IReadOnlyList<ManualLine>? lines = null;
        _ = await books.LoadAsync(userId, companyId, ct, d =>
        {
            var journal = Ledger.Journal(d.Documents, d.Assets, d.Company, Config, Start, date, d.Employees, d.Moves, d.ManualEntries);
            var balances = Ledger.TrialBalance(journal).ToDictionary(r => r.Account, r => r.Balance, StringComparer.Ordinal);
            lines = Revaluation.Lines(items, balances);
        }).ConfigureAwait(false) ?? throw new CompanyNotFoundException();

        var entry = ManualEntry.Create(companyId, date, $"Kur değerlemesi {Text(date)}", lines!, userId, clock.GetUtcNow());
        db.ManualEntries.Add(entry);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        await tx.CommitAsync(ct).ConfigureAwait(false);
        return entry.Id;
    }

    private YearEndStatus Compute(BooksData d, int year, YearEndOptions? options, IReadOnlyList<YearEndRow> entries,
        IReadOnlySet<int> closedYears, bool isOwner)
    {
        var closing = YearEnd.ClosingDate(year);
        var lines = Ledger.Journal(d.Documents, d.Assets, d.Company, Config, Start, closing, d.Employees, d.Moves, d.ManualEntries);
        var before = Ledger.TrialBalance(lines.Where(l => !(l.IsClosing && l.Date == closing)));
        var stock = before.FirstOrDefault(r => r.Account == "153")?.Balance ?? 0;

        IReadOnlyList<TrialRow> stale = [];
        string? blocker = null;
        YearEndPlan? plan = null;
        string? planError = null;
        if (d.Company.BookType != BookType.Balance)
        {
            blocker = "İşletme ve serbest meslek defterinde yıl sonu kapanış kaydı yapılmaz; yalnız bilanço esasında.";
        }
        else if (entries.Count > 0)
        {
            stale = YearEnd.Open(Ledger.TrialBalance(lines));
        }
        else
        {
            blocker = Blocker(d, year, lines, closedYears);
            try
            {
                plan = YearEnd.Plan(year, before, options);
            }
            catch (DomainException ex)
            {
                planError = ex.Message;
            }
        }
        return new YearEndStatus(year, d.Company.Name, d.Company.BookType, d.Company.LockedThrough, isOwner,
            entries, stale, blocker, plan, planError, stock, d.Unreadable);
    }

    /// <summary>Kapatmayı engelleyen neden: yıl bitmedi, önceki yıl açık ya da bozulmuş, 31.12 kilitli.</summary>
    private string? Blocker(BooksData d, int year, IReadOnlyList<JournalLine> lines, IReadOnlySet<int> closedYears)
    {
        var closing = YearEnd.ClosingDate(year);
        if (closing > books.Today) return $"{year} yılı henüz bitmedi; kapanış {Text(closing)} ya da sonrasında yapılır.";
        var open = lines.Where(l => l.Date.Year < year).Select(l => l.Date.Year).Distinct().Where(y => !closedYears.Contains(y)).Order().ToList();
        if (open.Count > 0) return $"Önce {open[0]} yılını kapatın: o yılda kayıt var.";
        foreach (var y in closedYears.Where(y => y < year).Order())
        {
            var end = YearEnd.ClosingDate(y);
            if (YearEnd.Open(Ledger.TrialBalance(lines.Where(l => l.Date <= end))).Count > 0)
                return $"{y} kapanışından sonra kayıt değişmiş (ör. mobil yan kayıt); önce {y} kapanışını geri alıp yeniden yapın.";
        }
        if (d.Company.LockedThrough is { } through && through >= closing)
            return $"Dönem {Text(through)} tarihine kadar kilitli; kapanış {Text(closing)} tarihine fiş yazar. Kilidi Aralık {year} öncesine çekin.";
        return null;
    }

    private Task<CompanyRole?> RoleAsync(Guid userId, Guid companyId, CancellationToken ct) =>
        db.Companies.VisibleWithRole(userId).AsNoTracking()
            .Where(x => x.Company.Id == companyId && (x.Role == CompanyRole.OfficeOwner || x.Role == CompanyRole.AssignedStaff))
            .Select(x => (CompanyRole?)x.Role)
            .SingleOrDefaultAsync(ct);

    private async Task EnsureOwnerAsync(Guid userId, Guid companyId, CancellationToken ct)
    {
        var role = await RoleAsync(userId, companyId, ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (role != CompanyRole.OfficeOwner) throw new DomainException("Yıl sonu kapanışını yalnız büro sahibi yapar ve geri alır.");
    }

    private async Task<IReadOnlyList<YearEndRow>> EntriesAsync(Guid companyId, int year, CancellationToken ct)
    {
        var closing = YearEnd.ClosingDate(year);
        var opening = YearEnd.OpeningDate(year);
        var rows = await db.ManualEntries.AsNoTracking()
            .Where(e => e.CompanyId == companyId
                && (((e.Kind == ManualKind.YearEnd || e.Kind == ManualKind.Closing) && e.Date == closing)
                    || (e.Kind == ManualKind.Opening && e.Date == opening)))
            .OrderBy(e => e.Date).ThenBy(e => e.CreatedAt)
            .ToListAsync(ct).ConfigureAwait(false);
        // Açılış tek başına "kapatılmış" saymaz (kapanış fişi yoksa yıl açık).
        return rows.Any(e => e.Kind != ManualKind.Opening)
            ? [.. rows.Select(e => new YearEndRow(e.Id, e.Kind, e.Date, e.Description, e.Total))]
            : [];
    }

    private async Task<IReadOnlySet<int>> ClosedYearsAsync(Guid companyId, CancellationToken ct)
    {
        var dates = await db.ManualEntries.AsNoTracking()
            .Where(e => e.CompanyId == companyId && (e.Kind == ManualKind.YearEnd || e.Kind == ManualKind.Closing))
            .Select(e => e.Date).Distinct()
            .ToListAsync(ct).ConfigureAwait(false);
        return dates.Select(d => d.Year).ToHashSet();
    }

    private static void ValidYear(int year)
    {
        if (year < 2000 || year > 2099) throw new DomainException("Yıl geçersiz.");
    }

    private static string Text(DateOnly date) => date.ToString("dd.MM.yyyy", CultureInfo.InvariantCulture);
}
