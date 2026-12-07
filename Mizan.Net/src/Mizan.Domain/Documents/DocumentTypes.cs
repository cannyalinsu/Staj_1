namespace Mizan.Domain.Documents;

/// <summary>Belge türü.</summary>
public enum DocType
{
    Receipt,
    EInvoice,
    EArchive,
    Invoice,
    Freelance,
    Other,
}

/// <summary>Alış (gider) mı satış (gelir) mı.</summary>
public enum Direction
{
    Purchase,
    Sale,
}

/// <summary>
/// Belgenin yaşamı: mükellef taslağı gönderir; müşavir onaylar, soru sorar ya da reddeder;
/// mükellef soruyu yanıtlayıp yeniden gönderir; onaylı belge muhasebe programına aktarılır.
/// </summary>
public enum DocStatus
{
    Draft,
    Sent,
    Approved,
    Question,
    Rejected,
    Exported,
}

/// <summary>Bilgi nereden okundu.</summary>
public enum DocSource
{
    Qr,
    Ocr,
    Manual,

    /// <summary>UBL-TR XML dosyasından (kesin).</summary>
    Xml,

    /// <summary>PDF'in metin katmanından.</summary>
    Pdf,
}

public enum Payment
{
    Cash,
    Card,
    Bank,
    Credit,
}

/// <summary>Gider türü ve varsayılan hesabı (MUHASEBE_BILGI.md §7).</summary>
public enum Category
{
    Fuel,
    Transport,
    Food,
    Market,
    Office,
    Utility,
    Rent,
    Cargo,
    Service,
    Goods,
    Fixture,
    Other,
}

public static class DocumentTypeRules
{
    public static bool IsInvoice(this DocType type) => type is DocType.EInvoice or DocType.EArchive or DocType.Invoice;

    /// <summary>Müşavirin kuyruğunda mı.</summary>
    public static bool InQueue(this DocStatus status) => status == DocStatus.Sent;

    /// <summary>Kayda girmiş sayılır (rapor ve beyan hesapları).</summary>
    public static bool Booked(this DocStatus status) => status is DocStatus.Approved or DocStatus.Exported;

    /// <summary>Varsayılan gider hesabı.</summary>
    public static string Account(this Category category) => category switch
    {
        Category.Cargo => "760",
        Category.Goods => "153",
        Category.Fixture => "255",
        _ => "770",
    };

    /// <summary>Binek araçla ilgili gider (%70 kuralı adayı).</summary>
    public static bool IsCarExpense(this Category category) => category is Category.Fuel or Category.Transport;

    /// <summary>Belge türünün adı (Flutter DocType.label).</summary>
    public static string Label(this DocType type) => type switch
    {
        DocType.Receipt => "Yazar kasa fişi",
        DocType.EInvoice => "e-Fatura",
        DocType.EArchive => "e-Arşiv fatura",
        DocType.Invoice => "Fatura",
        DocType.Freelance => "Serbest meslek makbuzu",
        _ => "Diğer belge",
    };

    /// <summary>Gider türünün adı (Flutter Category.label).</summary>
    public static string Label(this Category category) => category switch
    {
        Category.Fuel => "Akaryakıt",
        Category.Transport => "Ulaşım, otopark",
        Category.Food => "Yemek",
        Category.Market => "Market, mutfak",
        Category.Office => "Kırtasiye, ofis",
        Category.Utility => "Elektrik, su, iletişim",
        Category.Rent => "Kira",
        Category.Cargo => "Kargo",
        Category.Service => "Hizmet alımı",
        Category.Goods => "Ticari mal",
        Category.Fixture => "Demirbaş",
        _ => "Diğer",
    };

    public static string Label(this DocSource source) => source switch
    {
        DocSource.Qr => "Karekoddan okundu",
        DocSource.Ocr => "Yazıdan okundu",
        DocSource.Xml => "XML'den okundu (imzası denetlenmedi)",
        DocSource.Pdf => "PDF'ten okundu",
        _ => "Elle girildi",
    };
}
