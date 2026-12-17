namespace Mizan.Domain.Offices;

/// <summary>
/// Büro içi iş (görev): başlık, isteğe bağlı firma, son gün ve sorumlu çalışan. Büro sahibi hepsini görür ve yönetir;
/// çalışan kendisine atananı görür, tamamlar ve kendine iş açar. Sürümlü (xmin).
/// </summary>
public sealed class OfficeTask
{
    public const int TitleMax = 200;
    public const int NoteMax = 1000;

    /// <summary>Büro başına en çok açık iş.</summary>
    public const int MaxOpen = 2000;

    private OfficeTask() { }

    public Guid Id { get; private set; }
    public Guid OfficeId { get; private set; }
    public Guid? CompanyId { get; private set; }
    public string Title { get; private set; } = "";
    public string Note { get; private set; } = "";
    public DateOnly? Due { get; private set; }
    public Guid? AssigneeId { get; private set; }
    public DateTimeOffset? DoneAt { get; private set; }
    public Guid? DoneBy { get; private set; }
    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }

    public bool IsDone => DoneAt is not null;

    public static OfficeTask Create(Guid officeId, Guid userId, DateTimeOffset now) => new()
    {
        Id = Guid.NewGuid(), OfficeId = officeId, CreatedBy = userId, CreatedAt = now,
    };

    public void Edit(string? title, string? note, DateOnly? due, Guid? companyId, Guid? assigneeId)
    {
        Title = Text.Required(title, TitleMax, "Başlık");
        Note = Text.Optional(note, NoteMax, "Not");
        if (due is { Year: < 2000 or > 2100 }) throw new DomainException("Son gün geçersiz.");
        Due = due;
        CompanyId = companyId;
        AssigneeId = assigneeId;
    }

    public void Complete(Guid userId, DateTimeOffset now)
    {
        if (IsDone) return;
        DoneAt = now;
        DoneBy = userId;
    }

    public void Reopen()
    {
        DoneAt = null;
        DoneBy = null;
    }
}
