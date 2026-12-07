using Mizan.Domain.Companies;

namespace Mizan.Domain.Offices;

/// <summary>
/// Kişiyi büroya çalışan olarak katan tek kullanımlık davet. Kod biçimi, ömrü ve saklanışı mükellef davetiyle aynı
/// (<see cref="CompanyInvite"/>): kod yalnız özetiyle saklanır, büro sahibine bir kez gösterilir.
/// Katılan çalışan firma görmez; büro sahibi firmaları tek tek atar.
/// </summary>
public sealed class StaffInvite
{
    private StaffInvite(Guid id, Guid officeId, string codeHash, Guid createdBy, DateTimeOffset createdAt)
    {
        Id = id;
        OfficeId = officeId;
        CodeHash = codeHash;
        CreatedBy = createdBy;
        CreatedAt = createdAt;
        ExpiresAt = createdAt + CompanyInvite.Lifetime;
    }

    public Guid Id { get; private set; }
    public Guid OfficeId { get; private set; }
    public string CodeHash { get; private set; }
    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }
    public DateTimeOffset ExpiresAt { get; private set; }
    public Guid? UsedBy { get; private set; }
    public DateTimeOffset? UsedAt { get; private set; }

    public bool IsUsable(DateTimeOffset now) => UsedBy is null && now < ExpiresAt;

    public static StaffInvite Create(Guid officeId, Guid createdBy, string codeHash, DateTimeOffset now) =>
        new(Guid.CreateVersion7(now), officeId, codeHash, createdBy, now);

    /// <summary>Kullanıcıyı büronun çalışanı yapar ve kodu bitirir.</summary>
    public void Use(Office office, Guid userId, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(office);
        if (office.Id != OfficeId || !IsUsable(now)) throw new DomainException(CompanyInvite.InvalidMessage);
        office.AddStaff(userId);
        UsedBy = userId;
        UsedAt = now;
    }
}
