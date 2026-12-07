namespace Mizan.Domain.Documents;

/// <summary>Belgenin düzenlenebilir alanları (okuma sonucu ya da elle giriş).</summary>
public sealed record DocumentData(
    Direction Direction,
    DocType Type,
    string? PartyName,
    string? PartyTaxId,
    string? BuyerTaxId,
    string? Number,
    string? ZNo,
    string? Ettn,
    DateOnly? Date,
    IReadOnlyList<VatLine> Lines,
    decimal? Total,
    Payment Payment,
    Category Category,
    IReadOnlyCollection<string>? Uncertain = null,
    IReadOnlyList<InvoiceItem>? Items = null,
    string? PartyAddress = null,
    string? PartyTaxOffice = null);

/// <summary>Uygulamada kesilen satış faturasının kalemi (okunan belgelerde yok).</summary>
public sealed record InvoiceItem(string Name, decimal Qty, string Unit, decimal Price, int Rate);

/// <summary>
/// Fiş ya da fatura (alış ya da satış). Okunan değerler olduğu gibi saklanır (eksik/hatalı olabilir);
/// sorunları <see cref="DocumentChecks"/> gösterir, karar müşavirindir.
/// </summary>
public sealed class Document
{
    public const int PartyNameMax = 200;
    public const int NumberMax = 50;
    public const int EttnMax = 36;
    public const int NoteMax = 1000;
    public const int MaxLines = 10;
    public const int MaxItems = 100;
    public const int ItemNameMax = 200;
    public const int UnitMax = 20;
    public const int AddressMax = 300;
    public const int TaxOfficeMax = 100;

    /// <summary>numeric(18,2) sığar; gerçek bir fişte görülmeyecek kadar büyük tutarı reddeder.</summary>
    public const decimal MaxAmount = 999_999_999_999.99m;

    /// <summary>Okumada emin olunamayan alanların bilinen adları.</summary>
    public static readonly IReadOnlySet<string> UncertainKeys =
        new HashSet<string>(StringComparer.Ordinal) { "seller", "taxId", "date", "number", "total", "lines" };

    private List<VatLine> _lines = [];
    private List<string> _uncertain = [];
    private List<InvoiceItem> _items = [];

    private Document(Guid id, Guid companyId, Guid createdBy, DocSource source, DateTimeOffset createdAt)
    {
        Id = id;
        CompanyId = companyId;
        CreatedBy = createdBy;
        Source = source;
        CreatedAt = createdAt;
        Status = DocStatus.Draft;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public Direction Direction { get; private set; }
    public DocType Type { get; private set; }
    public DocStatus Status { get; private set; }
    public DocSource Source { get; private set; }

    /// <summary>Karşı taraf: alışta satıcı, satışta müşteri.</summary>
    public string? PartyName { get; private set; }
    public string? PartyTaxId { get; private set; }

    /// <summary>Alış belgesinde yazan alıcı (bizim firma olmalı).</summary>
    public string? BuyerTaxId { get; private set; }

    /// <summary>Fiş no ya da fatura no.</summary>
    public string? Number { get; private set; }
    public string? ZNo { get; private set; }
    public string? Ettn { get; private set; }
    public DateOnly? Date { get; private set; }
    /// <summary>Salt okunur görünüm (değiştirme girişimi hata verir); EF arka alana yazar.</summary>
    public IList<VatLine> Lines => _lines.AsReadOnly();
    public decimal? Total { get; private set; }
    public Payment Payment { get; private set; }
    public Category Category { get; private set; }

    /// <summary>Müşavirin sorusu ya da ret nedeni.</summary>
    public string? Note { get; private set; }

    /// <summary>Okumada emin olunmayan alanlar: seller, taxId, date, number, total, lines.</summary>
    public IReadOnlyList<string> Uncertain => _uncertain;

    /// <summary>Uygulamada kesilen faturanın kalemleri ve alıcı adresi (okunan belgelerde boş).</summary>
    public IList<InvoiceItem> Items => _items.AsReadOnly();
    public string? PartyAddress { get; private set; }
    public string? PartyTaxOffice { get; private set; }

    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }

    /// <summary>
    /// Ekleyen istemcinin verdiği istek kimliği: yanıt kaybolup aynı istek yeniden gelirse belge çoğalmaz.
    /// Yalnız aynı kullanıcının belgeleri arasında aranır (başkasının belgesinin varlığı yoklanamaz).
    /// </summary>
    public Guid? ClientRequestId { get; private set; }

    /// <summary>Fiş/fatura görüntüsünün son yüklenme zamanı; görüntü yoksa null. Görüntü değişince belgenin
    /// sürümü de değişir: müşavir gördüğünden farklı bir görüntüyü onaylamaz.</summary>
    public DateTimeOffset? ImageAt { get; private set; }

    /// <summary>Saklanan görüntü dosyasının kimliği: her yüklemede yeni dosya. Kayıt başarısız olursa yeni
    /// dosya silinir, eski kayıt eski dosyayı göstermeye devam eder (onaylanan görüntü sonradan değişmez).</summary>
    public Guid? ImageId { get; private set; }

    /// <summary>Eklenen dosyanın türü (<see cref="ImageId"/> varsa anlamlı). Mobil yalnız JPEG yükler.</summary>
    public FileKind FileKind { get; private set; }

    /// <summary>Belgeye dosya (görüntü, PDF ya da XML) eklenmiş.</summary>
    public bool HasFile => ImageId is not null;

    /// <summary>Eklenen dosya görüntü (JPEG/PNG): sayfada gösterilir, mobile verilir.</summary>
    public bool HasImage => HasFile && FileKind.IsImage();

    /// <summary>Son kararı veren müşavir (onay/soru/ret) ve zamanı.</summary>
    public Guid? ReviewedBy { get; private set; }
    public DateTimeOffset? ReviewedAt { get; private set; }

    public bool IsSale => Direction == Direction.Sale;
    public decimal VatTotal => Money.R2(_lines.Sum(l => l.Vat));
    public decimal BaseTotal => Money.R2(_lines.Sum(l => l.Base));

    /// <summary>Kural yılı için gün: belge tarihi, yoksa ekleniş günü (Türkiye saatiyle).</summary>
    public DateOnly Day => Date ?? DateOnly.FromDateTime(CreatedAt.ToOffset(TimeSpan.FromHours(3)).DateTime);

    public string Title => !string.IsNullOrWhiteSpace(PartyName) ? PartyName : IsSale ? "Satış" : TypeTitle(Type);

    /// <param name="requestId">İstemcinin istek kimliği (bkz. <see cref="ClientRequestId"/>).</param>
    public static Document Create(Guid companyId, Guid createdBy, DocSource source, DocumentData data, DateTimeOffset now, Guid? requestId = null)
    {
        if (!Enum.IsDefined(source)) throw new DomainException("Bilinmeyen kaynak.");
        if (requestId == Guid.Empty) throw new DomainException("İstek kimliği boş olamaz.");
        var doc = new Document(Guid.CreateVersion7(now), companyId, createdBy, source, now) { ClientRequestId = requestId };
        doc.Apply(data);
        return doc;
    }

    /// <summary>
    /// Okunanı düzeltme: taslakta, ya da müşavir soru sorduğunda/reddettiğinde. Müşavirdeki belge değişmez
    /// (incelediği tutar onayladığı tutar olmalı); kayda girmiş belge hiç değişmez.
    /// </summary>
    public void Update(DocumentData data)
    {
        if (Status.Booked()) throw new DomainException("Onaylanmış belge değiştirilemez.");
        if (Status == DocStatus.Sent)
            throw new DomainException("Müşavire gönderilmiş belge değiştirilemez; soru ya da ret gelirse düzeltilir.");
        Apply(data);
    }

    /// <summary>
    /// Dosya eklenir ya da değiştirilir; kayda girmiş belgenin dosyası değişmez. Müşavirdeki belgede değişebilir
    /// (mobil önce gönderir, sonra görüntüyü yükler); belge sürümü değiştiği için müşavirin eski sayfadan verdiği
    /// karar reddedilir.
    /// </summary>
    public void AttachFile(Guid fileId, FileKind kind, DateTimeOffset now)
    {
        if (Status.Booked()) throw new DomainException("Onaylanmış belgenin dosyası değiştirilemez.");
        if (fileId == Guid.Empty) throw new DomainException("Dosya kimliği boş olamaz.");
        if (!Enum.IsDefined(kind)) throw new DomainException("Bilinmeyen dosya türü.");
        ImageId = fileId;
        FileKind = kind;
        ImageAt = now;
    }

    /// <summary>Yalnız taslak silinir: müşavire gitmiş belge firmanın kaydıdır (VUK saklama yükümlülüğü).</summary>
    public void EnsureDeletable()
    {
        if (Status != DocStatus.Draft) throw new DomainException("Yalnız taslak silinebilir; gönderilmiş belge firmanın kaydıdır.");
    }

    /// <summary>Mükellef müşavire gönderir; soruya yanıt ya da düzeltilmiş ret de yeniden gönderilir.</summary>
    public void Submit()
    {
        if (Status is not (DocStatus.Draft or DocStatus.Question or DocStatus.Rejected))
            throw new DomainException("Belge zaten gönderilmiş.");
        Status = DocStatus.Sent;
    }

    /// <summary>Onaylı belge muhasebe programına aktarıldı (aktarım dosyası indirildikten sonra müşavir işaretler).</summary>
    public void MarkExported()
    {
        if (Status != DocStatus.Approved) throw new DomainException("Yalnız onaylı belge aktarıldı olarak işaretlenir.");
        Status = DocStatus.Exported;
    }

    public void Approve(Guid advisorId, DateTimeOffset now)
    {
        if (Status is not (DocStatus.Sent or DocStatus.Question))
            throw new DomainException("Yalnız müşavire gönderilmiş belge onaylanır.");
        Status = DocStatus.Approved;
        Note = null;
        Reviewed(advisorId, now);
    }

    /// <summary>Müşavir mükellefe soru sorar; belge mükellefin yanıtını bekler.</summary>
    public void Ask(Guid advisorId, string note, DateTimeOffset now)
    {
        if (Status != DocStatus.Sent) throw new DomainException("Yalnız kuyruktaki belgeye soru sorulur.");
        Note = Text.Required(note, NoteMax, "Soru");
        Status = DocStatus.Question;
        Reviewed(advisorId, now);
    }

    public void Reject(Guid advisorId, string note, DateTimeOffset now)
    {
        if (Status is not (DocStatus.Sent or DocStatus.Question))
            throw new DomainException("Yalnız müşavire gönderilmiş belge reddedilir.");
        Note = Text.Required(note, NoteMax, "Ret nedeni");
        Status = DocStatus.Rejected;
        Reviewed(advisorId, now);
    }

    private void Reviewed(Guid advisorId, DateTimeOffset now)
    {
        ReviewedBy = advisorId;
        ReviewedAt = now;
    }

    private void Apply(DocumentData data)
    {
        ArgumentNullException.ThrowIfNull(data);
        // JSON'dan "receipt, eInvoice" gibi birleşik değerle tanımsız enum gelebilir.
        if (!Enum.IsDefined(data.Direction) || !Enum.IsDefined(data.Type) || !Enum.IsDefined(data.Payment) || !Enum.IsDefined(data.Category))
            throw new DomainException("Bilinmeyen belge türü, yön, ödeme ya da gider türü.");
        if (data.Lines.Count > MaxLines) throw new DomainException($"En çok {MaxLines} KDV satırı olabilir.");
        foreach (var line in data.Lines)
        {
            if (line.Rate is < 0 or > 100) throw new DomainException("KDV oranı 0 ile 100 arasında olmalı.");
            if (line.Base < 0 || line.Vat < 0) throw new DomainException("Matrah ve KDV eksi olamaz.");
            if (line.Base > MaxAmount || line.Vat > MaxAmount) throw new DomainException("Tutar çok büyük.");
        }
        if (data.Total < 0) throw new DomainException("Toplam eksi olamaz.");
        if (data.Total > MaxAmount) throw new DomainException("Tutar çok büyük.");
        if (data.Uncertain?.Any(k => !UncertainKeys.Contains(k)) == true) throw new DomainException("Bilinmeyen alan adı.");
        var items = data.Items ?? [];
        if (items.Count > MaxItems) throw new DomainException($"En çok {MaxItems} fatura kalemi olabilir.");
        foreach (var item in items)
        {
            if (item.Rate is < 0 or > 100) throw new DomainException("KDV oranı 0 ile 100 arasında olmalı.");
            if (item.Qty <= 0 || item.Price < 0) throw new DomainException("Miktar sıfırdan büyük, fiyat eksi olmayan bir sayı olmalı.");
            // Önce tek tek: çarpım decimal sınırını aşmasın (OverflowException → 500 olurdu).
            if (item.Qty > MaxAmount || item.Price > MaxAmount || item.Qty * item.Price > MaxAmount)
                throw new DomainException("Tutar çok büyük.");
        }
        // Metinler önce denetlenir: hata olursa belge yarı değişmiş kalmasın.
        List<InvoiceItem> cleanItems = [.. items.Select(i => i with
        {
            Name = Text.Required(i.Name, ItemNameMax, "Kalem adı"),
            Unit = Text.Optional(i.Unit, UnitMax, "Birim") is { Length: > 0 } unit ? unit : "Adet",
        })];
        var address = Optional(data.PartyAddress, AddressMax, "Adres");
        var taxOffice = Optional(data.PartyTaxOffice, TaxOfficeMax, "Vergi dairesi");

        Direction = data.Direction;
        Type = data.Type;
        PartyName = Optional(data.PartyName, PartyNameMax, "Karşı taraf adı");
        PartyTaxId = Optional(data.PartyTaxId, 11, "Vergi no");
        BuyerTaxId = Optional(data.BuyerTaxId, 11, "Alıcı vergi no");
        Number = Optional(data.Number, NumberMax, "Belge no");
        ZNo = Optional(data.ZNo, NumberMax, "Z no");
        Ettn = Optional(data.Ettn, EttnMax, "ETTN");
        Date = data.Date;
        _lines = [.. data.Lines.Select(l => l with { Base = Money.R2(l.Base), Vat = Money.R2(l.Vat) })];
        Total = data.Total is { } total ? Money.R2(total) : null;
        Payment = data.Payment;
        Category = data.Category;
        _uncertain = [.. (data.Uncertain ?? []).Distinct(StringComparer.Ordinal)];
        _items = cleanItems;
        PartyAddress = address;
        PartyTaxOffice = taxOffice;
    }

    private static string? Optional(string? value, int max, string what)
    {
        var text = Text.Optional(value, max, what);
        return text.Length == 0 ? null : text;
    }

    private static string TypeTitle(DocType type) => type switch
    {
        DocType.Receipt => "Yazar kasa fişi",
        DocType.EInvoice => "e-Fatura",
        DocType.EArchive => "e-Arşiv fatura",
        DocType.Invoice => "Fatura",
        DocType.Freelance => "Serbest meslek makbuzu",
        _ => "Diğer belge",
    };
}
