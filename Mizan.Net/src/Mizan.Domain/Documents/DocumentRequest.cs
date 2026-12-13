namespace Mizan.Domain.Documents;

/// <summary>Belge isteğinin durumu.</summary>
public enum RequestStatus
{
    /// <summary>Mükelleften yanıt bekleniyor.</summary>
    Open,

    /// <summary>Mükellef belge bağladı ya da not yazdı; müşavir bakıp kapatır.</summary>
    Answered,

    /// <summary>Müşavir kapattı (yanıtlanmışsa tamamlandı, açıkken kapattıysa iptal).</summary>
    Closed,
}

/// <summary>
/// Müşavirin mükelleften istediği eksik belge ("Kasım akaryakıt faturası"). Mükellef bir belgeyle (yükleyip ya da var
/// olanı seçip) ya da notla ("bu belge yok") yanıtlar; müşavir yanıtı görüp kapatır ya da yetersizse yeniden açar.
/// </summary>
public sealed class DocumentRequest
{
    public const int TitleMax = 200;
    public const int NoteMax = 1000;
    public const int ReplyMax = 1000;

    private DocumentRequest(Guid id, Guid companyId, Guid createdBy, DateTimeOffset createdAt)
    {
        Id = id;
        CompanyId = companyId;
        CreatedBy = createdBy;
        CreatedAt = createdAt;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public string Title { get; private set; } = "";
    public string? Note { get; private set; }

    /// <summary>İsteğe bağlı son gün.</summary>
    public DateOnly? Due { get; private set; }
    public RequestStatus Status { get; private set; }

    /// <summary>Yanıttaki belge (aynı firmada).</summary>
    public Guid? DocumentId { get; private set; }

    /// <summary>Mükellefin notu.</summary>
    public string? Reply { get; private set; }
    public Guid? AnsweredBy { get; private set; }
    public DateTimeOffset? AnsweredAt { get; private set; }

    /// <summary>Açıkken kapatıldı (yanıt gelmeden iptal).</summary>
    public bool Cancelled { get; private set; }
    public DateTimeOffset? ClosedAt { get; private set; }

    /// <summary>İsteyen (kişi silinse de istek kalır: yabancı anahtar yok).</summary>
    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }

    /// <exception cref="DomainException">Başlık boş ya da uzun, not uzun, son gün geçersiz.</exception>
    public static DocumentRequest Create(Guid companyId, string title, string? note, DateOnly? due, Guid userId, DateTimeOffset now)
    {
        if (due is { } d && (d.Year < 2000 || d.Year > 2100)) throw new DomainException("Son gün geçersiz.");
        return new DocumentRequest(Guid.CreateVersion7(now), companyId, userId, now)
        {
            Title = Text.Required(title, TitleMax, "İstenen belge"),
            Note = NullIfEmpty(Text.Optional(note, NoteMax, "Açıklama")),
            Due = due,
            Status = RequestStatus.Open,
        };
    }

    /// <summary>Belgeyle ve/veya notla yanıtlar. Yalnız açık istek; belge kimliğinin aynı firmada olduğunu çağıran denetler.</summary>
    /// <exception cref="DomainException">İstek açık değil ya da yanıt boş.</exception>
    public void Answer(Guid? documentId, string? reply, Guid userId, DateTimeOffset now)
    {
        if (Status != RequestStatus.Open) throw new DomainException("Bu istek artık yanıt beklemiyor.");
        var text = NullIfEmpty(Text.Optional(reply, ReplyMax, "Not"));
        if (documentId is null && text is null) throw new DomainException("Bir belge seçin ya da not yazın.");
        DocumentId = documentId;
        Reply = text;
        AnsweredBy = userId;
        AnsweredAt = now;
        Status = RequestStatus.Answered;
    }

    /// <summary>Müşavir kapatır: yanıtlanmışsa tamamlandı, açıksa iptal.</summary>
    /// <exception cref="DomainException">Zaten kapalı.</exception>
    public void Close(DateTimeOffset now)
    {
        if (Status == RequestStatus.Closed) throw new DomainException("İstek zaten kapalı.");
        Cancelled = Status == RequestStatus.Open;
        Status = RequestStatus.Closed;
        ClosedAt = now;
    }

    /// <summary>Yanıt yetersizse müşavir yeniden açar; önceki yanıt silinir (mükellef yeniden yanıtlar).</summary>
    /// <exception cref="DomainException">İstek yanıtlanmış değil.</exception>
    public void Reopen()
    {
        if (Status != RequestStatus.Answered) throw new DomainException("Yalnız yanıtlanmış istek yeniden açılır.");
        Status = RequestStatus.Open;
        DocumentId = null;
        Reply = null;
        AnsweredBy = null;
        AnsweredAt = null;
    }

    /// <summary>
    /// Yanıttaki taslak silindi: bağ kalkar. Yalnız belgeyle yanıtlanmışsa (not yoksa) istek yeniden açılır; müşavir
    /// boş yanıt görmez, mükellef yeniden yanıtlar. Kapalı istek kapalı kalır.
    /// </summary>
    public void DocumentRemoved()
    {
        DocumentId = null;
        if (Status != RequestStatus.Answered || Reply is not null) return;
        Status = RequestStatus.Open;
        AnsweredBy = null;
        AnsweredAt = null;
    }

    private static string? NullIfEmpty(string text) => text.Length == 0 ? null : text;
}
