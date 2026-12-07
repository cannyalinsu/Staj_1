namespace Mizan.Domain.Offices;

public enum OfficeRole
{
    /// <summary>Büronun tüm firmalarını görür, çalışan ekler ve firma atar.</summary>
    Owner,

    /// <summary>Yalnız kendisine atanmış firmaları görür.</summary>
    Staff,
}

/// <summary>Müşavirlik bürosu: firmaların bağlı olduğu en üst kiracı.</summary>
public sealed class Office
{
    public const int NameMax = 200;

    private readonly List<OfficeMember> _members = [];

    private Office(Guid id, string name, DateTimeOffset createdAt)
    {
        Id = id;
        Name = name;
        CreatedAt = createdAt;
    }

    public Guid Id { get; private set; }
    public string Name { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }
    public IReadOnlyCollection<OfficeMember> Members => _members;

    /// <summary>Büroyu açan kişi ilk sahibidir.</summary>
    public static Office Create(string name, Guid ownerId, DateTimeOffset now)
    {
        var office = new Office(Guid.CreateVersion7(now), Text.Required(name, NameMax, "Büro adı"), now);
        office._members.Add(new OfficeMember(office.Id, ownerId, OfficeRole.Owner));
        return office;
    }

    public void Rename(string name) => Name = Text.Required(name, NameMax, "Büro adı");

    /// <summary>Muhasebe programına aktarım biçimleri (JSON, <see cref="Exports.ExportSettings"/>); null: varsayılan.</summary>
    public string? ExportSettings { get; private set; }

    public Exports.ExportSettings ExportLayouts => Mizan.Domain.Exports.ExportSettings.Decode(ExportSettings);

    /// <summary>Ayar kanonik JSON olarak saklanır (tanınmayan değer saklanmaz); varsayılanla aynıysa null.</summary>
    public void SetExports(Exports.ExportSettings settings)
    {
        ArgumentNullException.ThrowIfNull(settings);
        // Sınır, kanonik hâle getirmeden önce: büyük ayar sessizce varsayılana dönüp eski ayarı silmesin.
        var raw = settings.Encode();
        if (raw.Length > Mizan.Domain.Exports.ExportSettings.JsonMax) throw new DomainException("Aktarım ayarı çok büyük; başlıkları ya da hesap eşlemesini kısaltın.");
        var json = Mizan.Domain.Exports.ExportSettings.Decode(raw).Encode();
        ExportSettings = json == Mizan.Domain.Exports.ExportSettings.Default.Encode() ? null : json;
    }

    public OfficeRole? RoleOf(Guid userId) => _members.FirstOrDefault(m => m.UserId == userId)?.Role;

    public void AddStaff(Guid userId)
    {
        if (RoleOf(userId) is not null) throw new DomainException("Bu kişi zaten büroda.");
        _members.Add(new OfficeMember(Id, userId, OfficeRole.Staff));
    }

    /// <summary>Üyeyi çıkarır. Büro sahipsiz kalamaz.</summary>
    public void RemoveMember(Guid userId)
    {
        var member = _members.FirstOrDefault(m => m.UserId == userId)
            ?? throw new DomainException("Bu kişi büroda değil.");
        if (member.Role == OfficeRole.Owner && _members.Count(m => m.Role == OfficeRole.Owner) == 1)
            throw new DomainException("Büronun son sahibi çıkarılamaz; önce başka birini sahip yapın.");
        _members.Remove(member);
    }

    public void MakeOwner(Guid userId)
    {
        var member = _members.FirstOrDefault(m => m.UserId == userId)
            ?? throw new DomainException("Bu kişi büroda değil.");
        member.Role = OfficeRole.Owner;
    }
}

public sealed class OfficeMember
{
    internal OfficeMember(Guid officeId, Guid userId, OfficeRole role)
    {
        OfficeId = officeId;
        UserId = userId;
        Role = role;
    }

    public Guid OfficeId { get; private set; }
    public Guid UserId { get; private set; }
    public OfficeRole Role { get; internal set; }
}
