using Mizan.Domain.Offices;
using TaxIdRules = Mizan.Domain.TaxIds.TaxId;

namespace Mizan.Domain.Companies;

public enum BookType
{
    /// <summary>Bilanço esası.</summary>
    Balance,

    /// <summary>İşletme hesabı.</summary>
    Business,

    /// <summary>Serbest meslek.</summary>
    Freelance,
}

/// <summary>
/// Mükellef firma. Bir büroya bağlıysa büro sahipleri ve atanmış çalışanlar görür;
/// <see cref="Members"/> firmanın kendi kullanıcılarıdır (fiş yükleyen mükellef).
/// </summary>
public sealed class Company
{
    public const int NameMax = 200;
    public const int AddressMax = 500;
    public const int TaxOfficeMax = 100;

    private readonly List<CompanyMember> _members = [];
    private readonly List<CompanyAssignment> _assignments = [];

    private Company(Guid id, Guid? officeId, string name, string taxId, BookType bookType, DateTimeOffset createdAt)
    {
        Id = id;
        OfficeId = officeId;
        Name = name;
        TaxId = taxId;
        BookType = bookType;
        CreatedAt = createdAt;
    }

    public Guid Id { get; private set; }
    public Guid? OfficeId { get; private set; }

    /// <summary>Yalnız sorgularda (erişim kuralı) kullanılır; EF doldurur.</summary>
    public Office? Office { get; private set; }

    public string Name { get; private set; }

    /// <summary>VKN (10 hane) ya da TCKN (11 hane, şahıs firması).</summary>
    public string TaxId { get; private set; }

    public BookType BookType { get; private set; }

    /// <summary>İşletmeye kayıtlı binek otomobil var mı (%70 gider kuralı).</summary>
    public bool HasCar { get; private set; }

    public string Address { get; private set; } = "";
    public string TaxOffice { get; private set; } = "";
    public DateTimeOffset CreatedAt { get; private set; }

    /// <summary>
    /// Dönem kilidi: bu günü (bir ay sonu) dahil önceki tarihlere elle fiş girilmez, fiş değişmez, belge onaylanmaz.
    /// null ise kilit yok. Mükellef geç gelen belgeyi yine yükler; kuyrukta kilit açılana kadar bekler.
    /// </summary>
    public DateOnly? LockedThrough { get; private set; }

    /// <summary>Tarih kilitli dönemde mi.</summary>
    public bool IsLocked(DateOnly date) => LockedThrough is { } through && date <= through;

    /// <summary>Dönemi verilen ayın sonuna kadar kilitler; null kilidi kaldırır.</summary>
    /// <exception cref="DomainException">Tarih ay sonu değil ya da makul aralıkta değil.</exception>
    public void LockThrough(DateOnly? through)
    {
        if (through is { } t && (t.Day != DateTime.DaysInMonth(t.Year, t.Month) || t.Year < 2000 || t.Year > 2100))
            throw new DomainException("Kilit tarihi bir ayın son günü olmalı.");
        LockedThrough = through;
    }
    public IReadOnlyCollection<CompanyMember> Members => _members;
    public IReadOnlyCollection<CompanyAssignment> Assignments => _assignments;

    public static Company Create(Guid? officeId, string name, string taxId, BookType bookType, DateTimeOffset now) =>
        new(Guid.CreateVersion7(now), officeId, Text.Required(name, NameMax, "Firma adı"), ValidTaxId(taxId), ValidBookType(bookType), now);

    public void Update(string name, string taxId, BookType bookType, bool hasCar, string? address, string? taxOffice)
    {
        Name = Text.Required(name, NameMax, "Firma adı");
        TaxId = ValidTaxId(taxId);
        BookType = ValidBookType(bookType);
        HasCar = hasCar;
        Address = Text.Optional(address, AddressMax, "Adres");
        TaxOffice = Text.Optional(taxOffice, TaxOfficeMax, "Vergi dairesi");
    }

    public void AddMember(Guid userId)
    {
        if (_members.Any(m => m.UserId == userId)) throw new DomainException("Bu kişi zaten firmanın kullanıcısı.");
        _members.Add(new CompanyMember(Id, userId));
    }

    public void RemoveMember(Guid userId)
    {
        var member = _members.FirstOrDefault(m => m.UserId == userId)
            ?? throw new DomainException("Bu kişi firmanın kullanıcısı değil.");
        _members.Remove(member);
    }

    /// <summary>Büro çalışanına firmayı atar. Sahip zaten hepsini gördüğü için atanmaz.</summary>
    public void AssignStaff(Office office, Guid userId)
    {
        ArgumentNullException.ThrowIfNull(office);
        if (office.Id != OfficeId) throw new DomainException("Firma bu büroya bağlı değil.");
        switch (office.RoleOf(userId))
        {
            case null: throw new DomainException("Bu kişi büroda değil.");
            case OfficeRole.Owner: throw new DomainException("Büro sahibi tüm firmaları zaten görür.");
        }
        if (_assignments.Any(a => a.UserId == userId)) throw new DomainException("Firma bu kişiye zaten atanmış.");
        _assignments.Add(new CompanyAssignment(Id, userId));
    }

    public void Unassign(Guid userId)
    {
        var assignment = _assignments.FirstOrDefault(a => a.UserId == userId)
            ?? throw new DomainException("Firma bu kişiye atanmamış.");
        _assignments.Remove(assignment);
    }

    // Formdan sayı olarak gelen tanımsız değer (ör. 99) sonraki kuralları sessizce bozar.
    private static BookType ValidBookType(BookType bookType) =>
        Enum.IsDefined(bookType) ? bookType : throw new DomainException("Defter türü geçersiz.");

    // Yer tutucu (1111111111) yalnız karşı taraf için geçerlidir; firmanın kendi numarası gerçek olmalı.
    private static string ValidTaxId(string? taxId)
    {
        var trimmed = taxId?.Trim() ?? "";
        if (TaxIdRules.IsPlaceholder(trimmed) || !TaxIdRules.IsValid(trimmed))
            throw new DomainException("Vergi/T.C. kimlik numarası geçersiz.");
        return trimmed;
    }
}

/// <summary>Firmanın kendi kullanıcısı (mükellef).</summary>
public sealed class CompanyMember
{
    internal CompanyMember(Guid companyId, Guid userId)
    {
        CompanyId = companyId;
        UserId = userId;
    }

    public Guid CompanyId { get; private set; }
    public Guid UserId { get; private set; }
}

/// <summary>Büro çalışanının bu firmaya atanması.</summary>
public sealed class CompanyAssignment
{
    internal CompanyAssignment(Guid companyId, Guid userId)
    {
        CompanyId = companyId;
        UserId = userId;
    }

    public Guid CompanyId { get; private set; }
    public Guid UserId { get; private set; }
}
