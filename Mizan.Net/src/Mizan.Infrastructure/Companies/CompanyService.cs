using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Persistence;
using Npgsql;

namespace Mizan.Infrastructure.Companies;

/// <summary>Kullanıcının bu firmadaki konumu. Ekranda neyi görebileceğini/yapabileceğini belirler.</summary>
public enum CompanyRole
{
    /// <summary>Firmanın bürosunun sahibi.</summary>
    OfficeOwner,

    /// <summary>Büro çalışanı, firmaya atanmış.</summary>
    AssignedStaff,

    /// <summary>Firmanın kendi kullanıcısı (mükellef).</summary>
    Member,
}

/// <param name="Version">Satır sürümü: düzenleme ve silmede gönderilir, arada değiştiyse reddedilir.</param>
public sealed record CompanyRow(Guid Id, string Name, string TaxId, BookType BookType, string? OfficeName, CompanyRole Role,
    bool HasCar, string Address, string TaxOffice, uint Version = 0);

public sealed record CompanyDetail(
    Guid Id, string Name, string TaxId, BookType BookType, bool HasCar, string Address, string TaxOffice,
    string? OfficeName, CompanyRole Role, DateTimeOffset CreatedAt, uint Version)
{
    /// <summary>Firma bilgilerini büro sahibi ve atanmış çalışan değiştirir; mükellef yalnız görür.</summary>
    public bool CanEdit => Role is CompanyRole.OfficeOwner or CompanyRole.AssignedStaff;
}

public sealed record CompanyInput(string Name, string TaxId, BookType BookType, bool HasCar, string? Address, string? TaxOffice);

public sealed record OfficeChoice(Guid Id, string Name);

/// <summary>
/// Firma kullanım senaryoları. Her okuma <see cref="CompanyAccess.VisibleTo"/> ile süzülür;
/// görülemeyen firma "yok" sayılır (null / <see cref="CompanyNotFoundException"/>), varlığı sızmaz.
/// </summary>
public sealed class CompanyService(MizanDbContext db, TimeProvider clock)
{
    private static readonly CompareInfo Tr = CultureInfo.GetCultureInfo("tr-TR").CompareInfo;

    /// <summary>
    /// Görülen firmalar, ada göre. Arama ad ya da vergi numarasında, Türkçe büyük/küçük harf duyarsız
    /// (I/ı, İ/i). Süzme bellekte yapılır: veritabanı harmanlaması Türkçe kuralları bilmez;
    /// bir kullanıcının gördüğü firma sayısı yüzlerle sınırlı.
    /// </summary>
    public async Task<IReadOnlyList<CompanyRow>> ListAsync(Guid userId, string? search, CancellationToken ct)
    {
        var rows = await VisibleWithRole(userId)
            .Select(x => new { x.Company.Id, x.Company.Name, x.Company.TaxId, x.Company.BookType, OfficeName = x.Company.Office!.Name, x.Role,
                x.Company.HasCar, x.Company.Address, x.Company.TaxOffice,
                Version = EF.Property<uint>(x.Company, CompanyConfiguration.CompanyVersion) })
            .ToListAsync(ct).ConfigureAwait(false);

        var term = search?.Trim() ?? "";
        return rows
            .Where(r => term.Length == 0
                || Tr.IndexOf(r.Name, term, CompareOptions.IgnoreCase) >= 0
                || r.TaxId.Contains(term, StringComparison.Ordinal))
            .OrderBy(r => r.Name, StringComparer.Create(CultureInfo.GetCultureInfo("tr-TR"), ignoreCase: true))
            .Select(r => new CompanyRow(r.Id, r.Name, r.TaxId, r.BookType, r.OfficeName, r.Role, r.HasCar, r.Address, r.TaxOffice, r.Version))
            .ToList();
    }

    public async Task<CompanyDetail?> GetAsync(Guid userId, Guid companyId, CancellationToken ct) =>
        await VisibleWithRole(userId)
            .Where(x => x.Company.Id == companyId)
            .Select(x => new CompanyDetail(
                x.Company.Id, x.Company.Name, x.Company.TaxId, x.Company.BookType, x.Company.HasCar,
                x.Company.Address, x.Company.TaxOffice, x.Company.Office!.Name, x.Role, x.Company.CreatedAt,
                EF.Property<uint>(x.Company, CompanyConfiguration.CompanyVersion)))
            .SingleOrDefaultAsync(ct).ConfigureAwait(false);

    /// <summary>Kullanıcı bir müşavir bürosunun sahibi ya da çalışanı mı (web'de müşavir ekranlarını görür).</summary>
    public Task<bool> IsAdvisorAsync(Guid userId, CancellationToken ct) =>
        db.Offices.AnyAsync(o => o.Members.Any(m => m.UserId == userId), ct);

    /// <summary>Kullanıcının sahibi olduğu bürolar: yalnız bunlara firma ekleyebilir.</summary>
    public async Task<IReadOnlyList<OfficeChoice>> OwnedOfficesAsync(Guid userId, CancellationToken ct) =>
        await db.Offices
            .Where(o => o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner))
            .OrderBy(o => o.Name)
            .Select(o => new OfficeChoice(o.Id, o.Name))
            .ToListAsync(ct).ConfigureAwait(false);

    /// <exception cref="DomainException">Girdi geçersiz, kişi büronun sahibi değil ya da vergi numarası büroda kayıtlı.</exception>
    public async Task<Guid> CreateAsync(Guid userId, Guid officeId, CompanyInput input, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(input);
        var isOwner = await db.Offices.AnyAsync(
            o => o.Id == officeId && o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner), ct).ConfigureAwait(false);
        if (!isOwner) throw new DomainException("Bu büroya firma ekleme yetkiniz yok.");

        var company = Company.Create(officeId, input.Name, input.TaxId, input.BookType, clock.GetUtcNow());
        company.Update(input.Name, input.TaxId, input.BookType, input.HasCar, input.Address, input.TaxOffice);
        await EnsureTaxIdFreeAsync(officeId, company.TaxId, exceptId: null, ct).ConfigureAwait(false);

        db.Companies.Add(company);
        await SaveAsync(ct).ConfigureAwait(false);
        return company.Id;
    }

    /// <param name="version">Formun açıldığı andaki sürüm (<see cref="CompanyDetail.Version"/>); arada değiştiyse reddedilir.</param>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kullanıcı göremiyor.</exception>
    /// <exception cref="DomainException">
    /// Girdi geçersiz, yetki yok, vergi numarası büroda kayıtlı, kilitli dönemde defter türü/araç değişiyor ya da kayıt arada değişti.
    /// </exception>
    public async Task UpdateAsync(Guid userId, Guid companyId, CompanyInput input, uint version, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(input);
        var found = await VisibleWithRole(userId).Where(x => x.Company.Id == companyId)
            .SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (found.Role == CompanyRole.Member) throw new DomainException("Firma bilgilerini yalnız müşavir bürosu değiştirebilir.");

        var company = found.Company;
        // Çalışan VKN değiştiremez: büro genelindeki çakışma denetimi ona atanmamış firmaların varlığını gösterirdi.
        if (found.Role != CompanyRole.OfficeOwner && input.TaxId.Trim() != company.TaxId)
            throw new DomainException("Vergi numarasını yalnız büro sahibi değiştirebilir.");

        // Belgenin yevmiyesi saklanmaz, firmanın bugünkü ayarıyla yeniden üretilir (araç gideri 770/689 bölünmesi): kilitli
        // ya da kapatılmış dönemin defteri sessizce değişmesin. Kilit arada değişirse sürüm denetimi (xmin) reddeder.
        if (company.LockedThrough is { } through && (input.BookType != company.BookType || input.HasCar != company.HasCar))
            throw new DomainException(
                $"Dönem {through.ToString("dd.MM.yyyy", System.Globalization.CultureInfo.InvariantCulture)} tarihine kadar kilitli; defter türü ve "
                + "şirket aracı değişirse kilitli dönemin kayıtları da değişir. Önce kilidi kaldırın (kapatılmış yılda önce kapanışı geri alın).");
        db.Entry(company).Property<uint>(CompanyConfiguration.CompanyVersion).OriginalValue = version;
        company.Update(input.Name, input.TaxId, input.BookType, input.HasCar, input.Address, input.TaxOffice);
        if (company.OfficeId is { } officeId)
            await EnsureTaxIdFreeAsync(officeId, company.TaxId, company.Id, ct).ConfigureAwait(false);
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>
    /// Firmayı siler: yalnız büro sahibi, yalnız belgesi, yan kaydı (demirbaş, personel, cari) ve mükellefi olmayan firma
    /// (VUK saklama süresi: defter bilgisi sessizce gitmez; mükellefin telefonda gönderilmemiş fişi olabilir).
    /// Çalışan atamaları ve davetler firmayla gider.
    /// </summary>
    /// <param name="version">Kullanıcının gördüğü sürüm; arada değiştiyse reddedilir.</param>
    /// <exception cref="CompanyNotFoundException">Firma yok ya da kullanıcı göremiyor.</exception>
    /// <exception cref="DomainException">Yetki yok, firmada belge/kayıt var ya da kayıt arada değişti.</exception>
    public async Task DeleteAsync(Guid userId, Guid companyId, uint version, CancellationToken ct)
    {
        var found = await VisibleWithRole(userId).Where(x => x.Company.Id == companyId)
            .SingleOrDefaultAsync(ct).ConfigureAwait(false) ?? throw new CompanyNotFoundException();
        if (found.Role != CompanyRole.OfficeOwner) throw new DomainException("Firmayı yalnız büro sahibi silebilir.");
        if (found.Company.Members.Count > 0)
            throw new DomainException("Mükellefi bağlı firma silinemez: mükellefin telefonunda gönderilmemiş fişi olabilir.");

        var hasBooks = await db.Documents.AnyAsync(d => d.CompanyId == companyId, ct).ConfigureAwait(false)
            || await db.CompanyRecords.AnyAsync(r => r.CompanyId == companyId, ct).ConfigureAwait(false)
            || await db.ManualEntries.AnyAsync(e => e.CompanyId == companyId, ct).ConfigureAwait(false)
            || await db.BankStatements.AnyAsync(s => s.CompanyId == companyId, ct).ConfigureAwait(false);
        if (hasBooks) throw HasBooks();
        if (await db.FeeEntries.AnyAsync(e => e.CompanyId == companyId, ct).ConfigureAwait(false))
            throw new DomainException("Ücret hareketi olan firma silinemez; önce Ücretler sayfasından hareketleri silin.");

        db.Entry(found.Company).Property<uint>(CompanyConfiguration.CompanyVersion).OriginalValue = version;
        db.Companies.Remove(found.Company);
        try
        {
            await SaveAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.ForeignKeyViolation })
        {
            // Denetimden sonra aynı anda belge/kayıt eklendi: yabancı anahtar (Restrict) silmeyi durdurur.
            throw HasBooks();
        }
    }

    private static DomainException HasBooks() =>
        new("Belgesi ya da kaydı (demirbaş, personel, cari, elle fiş, banka ekstresi) olan firma silinemez: yasal saklama süresi boyunca kalır.");

    private IQueryable<CompanyWithRole> VisibleWithRole(Guid userId) => db.Companies.VisibleWithRole(userId);

    private async Task EnsureTaxIdFreeAsync(Guid officeId, string taxId, Guid? exceptId, CancellationToken ct)
    {
        var taken = await db.Companies.AnyAsync(
            c => c.OfficeId == officeId && c.TaxId == taxId && c.Id != exceptId, ct).ConfigureAwait(false);
        if (taken) throw DuplicateTaxId();
    }

    private async Task SaveAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateConcurrencyException)
        {
            throw new DomainException("Firma bu arada başka biri tarafından değiştirildi. Sayfayı yenileyip tekrar deneyin.");
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Ön denetimi aynı anda geçen iki kayıt: benzersiz dizin ikincisini durdurur.
            throw DuplicateTaxId();
        }
    }

    private static DomainException DuplicateTaxId() => new("Bu vergi numarasıyla büroda zaten bir firma var.");
}

/// <summary>Firma yok ya da kullanıcı göremiyor; ikisi ayırt edilmez (404).</summary>
public sealed class CompanyNotFoundException() : Exception("Firma bulunamadı.");
