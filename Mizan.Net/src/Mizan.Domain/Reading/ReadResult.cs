using Mizan.Domain.Documents;

namespace Mizan.Domain.Reading;

/// <summary>
/// Bir okuyucunun bulduğu alanlar (Flutter: lib/domain/read_result.dart). Değerler olduğu gibi gelir;
/// <see cref="ToData"/> belgeye sığmayanı atar ve "kontrol et" alanı yapar.
/// </summary>
public sealed record ReadResult(DocSource Source)
{
    public DocType Type { get; init; } = DocType.Receipt;
    public string? PartyName { get; init; }

    /// <summary>Belgeyi düzenleyen (satıcı) vergi no.</summary>
    public string? PartyTaxId { get; init; }

    /// <summary>Belgedeki alıcı vergi no.</summary>
    public string? BuyerTaxId { get; init; }

    /// <summary>Alıcı adı (satış belgesinde karşı taraf).</summary>
    public string? BuyerName { get; init; }
    public string? Number { get; init; }
    public string? ZNo { get; init; }
    public string? Ettn { get; init; }
    public DateOnly? Date { get; init; }
    public IReadOnlyList<VatLine> Lines { get; init; } = [];
    public decimal? Total { get; init; }
    public Payment? Payment { get; init; }
    public Category? Category { get; init; }

    /// <summary>Emin olunmayan alanlar (<see cref="Document.UncertainKeys"/>).</summary>
    public IReadOnlySet<string> Uncertain { get; init; } = new HashSet<string>(StringComparer.Ordinal);

    /// <summary>Hiçbir alan okunamadı: "Daha net fotoğraf yükle ya da elle gir."</summary>
    public bool IsEmpty => PartyTaxId is null && Number is null && Ettn is null && Date is null && Lines.Count == 0 && Total is null;

    /// <summary>
    /// Belge verisine çevirir. Satışta karşı taraf alıcıdır. Belgeye sığmayan (eksi, çok büyük, uzun, oranı geçersiz)
    /// değer atılır ve alanı "kontrol et" olur: okunan dosya kaydı hiçbir zaman bozmaz.
    /// </summary>
    public DocumentData ToData(Direction direction, Payment fallbackPayment = Documents.Payment.Card)
    {
        var uncertain = new HashSet<string>(Uncertain.Where(Document.UncertainKeys.Contains), StringComparer.Ordinal);
        var sale = direction == Direction.Sale;

        var lines = Lines.Where(Fits).Take(Document.MaxLines).ToList();
        if (lines.Count != Lines.Count) uncertain.Add("lines");

        var total = Total;
        if (total is < 0 or > Document.MaxAmount)
        {
            total = null;
            uncertain.Add("total");
        }

        var partyName = Cut(sale ? BuyerName : PartyName, Document.PartyNameMax, "seller", uncertain);
        var partyTaxId = Digits(sale ? BuyerTaxId : PartyTaxId, "taxId", uncertain);
        var buyerTaxId = sale ? null : Digits(BuyerTaxId, null, uncertain);
        var number = Cut(Number, Document.NumberMax, "number", uncertain);
        var zNo = Cut(ZNo, Document.NumberMax, "number", uncertain);
        var ettn = Cut(Ettn, Document.EttnMax, null, uncertain);

        // Satışta "seller" alanı karşı tarafın (alıcının) adıdır; karekodda alıcı adı da yok.
        var type = sale && Type == DocType.Receipt ? DocType.Invoice : Type;
        return new DocumentData(direction, type, partyName, partyTaxId, buyerTaxId, number, zNo, ettn, Date, lines, total,
            Payment ?? fallbackPayment, Category ?? Documents.Category.Other, [.. uncertain.Order(StringComparer.Ordinal)]);
    }

    private static bool Fits(VatLine l) =>
        l.Rate is >= 0 and <= 100 && l.Base is >= 0 and <= Document.MaxAmount && l.Vat is >= 0 and <= Document.MaxAmount;

    private static string? Cut(string? value, int max, string? key, HashSet<string> uncertain)
    {
        var text = value?.Trim();
        if (string.IsNullOrEmpty(text)) return null;
        if (text.Length <= max && !text.Any(char.IsControl)) return text;
        if (key is not null) uncertain.Add(key);
        return null;
    }

    /// <summary>Vergi no yalnız 10–11 rakam olabilir; değilse atılır.</summary>
    private static string? Digits(string? value, string? key, HashSet<string> uncertain)
    {
        var text = value?.Trim();
        if (string.IsNullOrEmpty(text)) return null;
        if (text.Length is 10 or 11 && text.All(char.IsAsciiDigit)) return text;
        if (key is not null) uncertain.Add(key);
        return null;
    }
}
