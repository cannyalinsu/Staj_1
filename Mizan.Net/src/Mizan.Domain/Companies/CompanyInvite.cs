namespace Mizan.Domain.Companies;

/// <summary>
/// Mükellefi firmaya katan tek kullanımlık davet. Kodun kendisi saklanmaz, yalnız özeti
/// (<see cref="CodeHash"/>); kod müşavire bir kez gösterilir.
/// </summary>
public sealed class CompanyInvite
{
    /// <summary>31^10 ≈ 8·10^14 olasılık: hız sınırına takılmadan tahmin edilemez.</summary>
    public const int CodeLength = 10;

    /// <summary>Karışabilen harf/rakam yok (0/O, 1/I/L): telefonda elle yazılır.</summary>
    public const string Alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

    public static readonly TimeSpan Lifetime = TimeSpan.FromDays(7);

    /// <summary>Geçersiz, kullanılmış ve süresi dolmuş kod aynı iletiyi verir (kodların varlığı yoklanamasın).</summary>
    public const string InvalidMessage = "Davet kodu geçersiz ya da süresi dolmuş.";

    private CompanyInvite(Guid id, Guid companyId, string codeHash, Guid createdBy, DateTimeOffset createdAt)
    {
        Id = id;
        CompanyId = companyId;
        CodeHash = codeHash;
        CreatedBy = createdBy;
        CreatedAt = createdAt;
        ExpiresAt = createdAt + Lifetime;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public string CodeHash { get; private set; }
    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }
    public DateTimeOffset ExpiresAt { get; private set; }
    public Guid? UsedBy { get; private set; }
    public DateTimeOffset? UsedAt { get; private set; }

    public bool IsUsable(DateTimeOffset now) => UsedBy is null && now < ExpiresAt;

    public static CompanyInvite Create(Guid companyId, Guid createdBy, string codeHash, DateTimeOffset now) =>
        new(Guid.CreateVersion7(now), companyId, codeHash, createdBy, now);

    /// <summary>Kullanıcıyı firmanın mükellefi yapar ve kodu bitirir.</summary>
    public void Use(Company company, Guid userId, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(company);
        if (company.Id != CompanyId || !IsUsable(now)) throw new DomainException(InvalidMessage);
        company.AddMember(userId);
        UsedBy = userId;
        UsedAt = now;
    }

    /// <summary>Elle yazılan kodu karşılaştırılabilir biçime getirir: boşluk/tire atılır, büyük harf (kültürden bağımsız).</summary>
    public static string Normalize(string? code) =>
        new([.. (code ?? "").Where(c => !char.IsWhiteSpace(c) && c != '-').Select(char.ToUpperInvariant)]);
}
