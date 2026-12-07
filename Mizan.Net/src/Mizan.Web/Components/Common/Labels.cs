using System.Globalization;
using Mizan.Domain;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;
using Mizan.Infrastructure.Companies;

namespace Mizan.Web.Components.Common;

public static class Labels
{
    public static string Of(BookType type) => type switch
    {
        BookType.Balance => "Bilanço esası",
        BookType.Business => "İşletme hesabı",
        BookType.Freelance => "Serbest meslek",
        _ => type.ToString(),
    };

    public static string Of(CompanyRole role) => role switch
    {
        CompanyRole.OfficeOwner => "Büro sahibi",
        CompanyRole.AssignedStaff => "Atanmış çalışan",
        CompanyRole.Member => "Mükellef",
        _ => role.ToString(),
    };

    public static string Of(DocType type) => type switch
    {
        DocType.Receipt => "Yazar kasa fişi",
        DocType.EInvoice => "e-Fatura",
        DocType.EArchive => "e-Arşiv fatura",
        DocType.Invoice => "Fatura",
        DocType.Freelance => "Serbest meslek makbuzu",
        _ => "Diğer belge",
    };

    /// <summary>Listelerdeki harf rozeti (Flutter sürümüyle aynı).</summary>
    public static string Badge(DocType type) => type switch
    {
        DocType.Receipt => "Ö",
        DocType.EArchive => "E",
        DocType.Freelance => "S",
        DocType.Other => "B",
        _ => "F",
    };

    public static string Of(DocStatus status) => status switch
    {
        DocStatus.Draft => "Taslak",
        DocStatus.Sent => "Onay bekliyor",
        DocStatus.Approved => "Onaylandı",
        DocStatus.Question => "Soru var",
        DocStatus.Rejected => "Reddedildi",
        DocStatus.Exported => "Aktarıldı",
        _ => status.ToString(),
    };

    public static string Of(Direction direction) => direction == Direction.Sale ? "Satış" : "Alış";

    public static string Of(Payment payment) => payment switch
    {
        Payment.Cash => "Nakit",
        Payment.Card => "Kart",
        Payment.Bank => "Banka",
        _ => "Vadeli",
    };

    public static string Of(Category category) => category switch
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

    /// <summary>Okumada emin olunmayan alan adları.</summary>
    public static string Field(string key) => key switch
    {
        "seller" => "Satıcı",
        "taxId" => "Vergi no",
        "date" => "Tarih",
        "number" => "Belge no",
        "total" => "Toplam",
        "lines" => "KDV satırları",
        _ => key,
    };

    public static string Css(Level level) => level switch
    {
        Level.Error => "lv-error",
        Level.Warning => "lv-warn",
        _ => "lv-info",
    };

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    public static string Date(DateOnly? date) => date?.ToString("dd.MM.yyyy", CultureInfo.InvariantCulture) ?? "—";

    public static string Amount(decimal? amount) => amount is { } a ? Money.Tl(a) : "—";

    public static string LongDate(DateTimeOffset at) => at.ToOffset(TimeSpan.FromHours(3)).ToString("d MMMM yyyy HH:mm", Tr);

    public static string Of(DepreciationMethod method) => method == DepreciationMethod.Declining ? "Azalan bakiyeler" : "Normal";

    public static string Of(Incentive incentive) => incentive switch
    {
        Incentive.Standard => "2 puan",
        Incentive.Manufacturing => "5 puan (imalat)",
        _ => "Teşvik yok",
    };

    public static string Of(MoveKind kind) => kind == MoveKind.Payment ? "Ödeme" : "Tahsilat";

    public static string Of(MoveMethod method) => method switch
    {
        MoveMethod.Cash => "Nakit",
        MoveMethod.Cheque => "Çek",
        MoveMethod.Note => "Senet",
        _ => "Banka",
    };

    public static string Of(PaperStatus status) => status switch
    {
        PaperStatus.Settled => "Kapandı",
        PaperStatus.Bounced => "Karşılıksız",
        _ => "Portföyde",
    };
}
