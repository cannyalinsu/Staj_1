using System.Globalization;
using System.Text.RegularExpressions;
using Mizan.Domain.Documents;
using TaxIdRules = Mizan.Domain.TaxIds.TaxId;

namespace Mizan.Domain.Reading;

/// <summary>
/// e-Fatura / e-Arşiv PDF'inin metin katmanı (GİB görünümü: "VKN:", "ETTN:", "Fatura No:", "Hesaplanan KDV(%20)",
/// "Vergiler Dahil Toplam Tutar"). Yazı OCR'sız gelir; etiketli alanlar kesin sayılır. Ünvan etiketsizdir
/// (ilk satır): "kontrol et" olur.
/// </summary>
public static partial class InvoiceTextReader
{
    /// <summary>Okunacak en uzun metin; e-fatura birkaç sayfadır.</summary>
    public const int MaxLength = 200_000;

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    /// <summary>e-fatura metni değilse (ETTN ya da fatura no yoksa) null.</summary>
    public static ReadResult? Parse(IReadOnlyList<string> lines)
    {
        ArgumentNullException.ThrowIfNull(lines);
        try
        {
            return ParseLines(lines);
        }
        catch (RegexMatchTimeoutException)
        {
            return null;
        }
    }

    private static ReadResult? ParseLines(IReadOnlyList<string> lines)
    {
        var rows = lines.Select(l => Space().Replace(l, " ").Trim()).Where(l => l.Length > 0).ToList();
        var text = string.Join('\n', rows);
        if (text.Length > MaxLength) text = text[..MaxLength];

        var ettn = Ettn().Match(text) is { Success: true } e ? e.Groups[1].Value.ToLowerInvariant() : null;
        var number = InvoiceNo().Match(text) is { Success: true } n ? n.Groups[1].Value.ToUpper(Tr) : null;
        if (ettn is null && number is null) return null;

        var uncertain = new HashSet<string>(StringComparer.Ordinal) { "seller" };

        // "SAYIN" bloğundan önceki vergi no satıcının, sonraki alıcınındır; blok yoksa sırayla.
        var buyerAt = Dear().Match(text) is { Success: true } d ? d.Index : -1;
        var ids = TaxIdLabel().Matches(text).Select(m => (m.Index, Id: m.Groups[1].Value)).ToList();
        var sellerId = buyerAt < 0 ? ids.FirstOrDefault().Id : ids.FirstOrDefault(i => i.Index < buyerAt).Id;
        var buyerId = buyerAt < 0 ? ids.Skip(1).FirstOrDefault().Id : ids.FirstOrDefault(i => i.Index > buyerAt).Id;
        if (sellerId is null || !TaxIdRules.IsValid(sellerId)) uncertain.Add("taxId");

        var date = DateOf(InvoiceDate().Match(text));
        if (date is null) uncertain.Add("date");
        if (number is null) uncertain.Add("number");

        var type = text.Contains("EARSIV", StringComparison.OrdinalIgnoreCase) || text.Contains("e-Arşiv", StringComparison.OrdinalIgnoreCase)
            ? DocType.EArchive : DocType.EInvoice;

        var withTax = AmountAfter(TotalWithTax(), text);
        var payable = AmountAfter(Payable(), text);
        var total = withTax ?? payable;
        if (total is null) uncertain.Add("total");

        var vats = RatedAmounts(VatByRate(), text);
        var bases = RatedAmounts(BaseByRate(), text);
        var vatLines = new List<VatLine>();
        foreach (var (rate, vat) in vats.OrderBy(v => v.Key))
        {
            decimal @base;
            if (bases.TryGetValue(rate, out var b)) @base = b;
            else if (vats.Count == 1 && total is { } t && t >= vat) @base = t - vat;
            else
            {
                // Matrah yazmıyor: KDV'den geri hesaplanır (kuruş farkı olabilir).
                if (rate == 0) continue;
                @base = Money.R2(vat * 100 / rate);
                uncertain.Add("lines");
            }
            if (@base == 0 && vat == 0) continue;
            vatLines.Add(new VatLine(rate, @base, vat));
        }
        if (vatLines.Count == 0) uncertain.Add("lines");

        return new ReadResult(DocSource.Pdf)
        {
            Type = type,
            PartyName = rows.Count > 0 && !Label().IsMatch(rows[0]) ? rows[0] : null,
            PartyTaxId = sellerId,
            BuyerTaxId = buyerId,
            Number = number,
            Ettn = ettn,
            Date = date,
            Lines = vatLines,
            Total = total,
            Uncertain = uncertain,
        };
    }

    /// <summary>Türkçe tutar: <c>1.234,56</c> ya da <c>1234,56</c>.</summary>
    internal static decimal? ParseAmount(string s)
    {
        var plain = s.Replace(".", "", StringComparison.Ordinal).Replace(',', '.');
        return decimal.TryParse(plain, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var d) && d <= Document.MaxAmount ? d : null;
    }

    private static decimal? AmountAfter(Regex label, string text) =>
        label.Match(text) is { Success: true } m ? ParseAmount(m.Groups["amount"].Value) : null;

    /// <summary>Oran → tutar; aynı oran birden çok yazılmışsa (sayfa altı tekrar) ilki geçer.</summary>
    private static Dictionary<int, decimal> RatedAmounts(Regex label, string text)
    {
        var result = new Dictionary<int, decimal>();
        foreach (Match m in label.Matches(text))
        {
            if (!int.TryParse(m.Groups["rate"].Value, NumberStyles.None, CultureInfo.InvariantCulture, out var rate) || rate > 100) continue;
            if (ParseAmount(m.Groups["amount"].Value) is { } amount) result.TryAdd(rate, amount);
        }
        return result;
    }

    private static DateOnly? DateOf(Match m)
    {
        if (!m.Success) return null;
        var s = $"{m.Groups["d"].Value}.{m.Groups["m"].Value}.{m.Groups["y"].Value}";
        return DateOnly.TryParseExact(s, "dd.MM.yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) ? date : null;
    }

    /// <summary>Bir eşleşmenin en uzun süresi (ms): kötü niyetli metin işlemciyi tutamasın.</summary>
    private const int Timeout = 250;

    private const string Amount = @"(?<amount>\d{1,3}(?:\.\d{3})+,\d{2}|\d+,\d{2})";

    /// <summary>Her tür boşluk (Unicode dahil) tek boşluğa: etiketlerdeki <c>\s*</c> uzun boşlukta geri izlemesin.</summary>
    [GeneratedRegex(@"\s+", RegexOptions.None, Timeout)]
    private static partial Regex Space();

    [GeneratedRegex(@"ETTN\s*:?\s*([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\b", RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex Ettn();

    [GeneratedRegex(@"Fatura\s*No\s*:?\s*([A-Za-z0-9]{3}20\d{11})\b", RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex InvoiceNo();

    [GeneratedRegex(@"Fatura\s*Tarihi\s*:?\s*(?<d>\d{2})[-./](?<m>\d{2})[-./](?<y>\d{4})", RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex InvoiceDate();

    [GeneratedRegex(@"^SAYIN\b", RegexOptions.Multiline | RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex Dear();

    [GeneratedRegex(@"(?:\bVKN|\bTCKN|V\.K\.N\.?|Vergi\s*(?:Kimlik\s*)?No(?:su)?|T\.?C\.?\s*Kimlik\s*No)\s*:?\s*(\d{10,11})\b", RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex TaxIdLabel();

    [GeneratedRegex(@"Vergiler\s*Dahil\s*Toplam\s*Tutar\s*:?\s*" + Amount, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex TotalWithTax();

    [GeneratedRegex(@"Ödenecek\s*Tutar\s*:?\s*" + Amount, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex Payable();

    [GeneratedRegex(@"Hesaplanan\s*KDV\s*\(?\s*%\s*(?<rate>\d{1,3})(?:[.,]0+)?\s*\)?\s*:?\s*" + Amount, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex VatByRate();

    [GeneratedRegex(@"KDV\s*Matrah[ıi]\s*\(?\s*%\s*(?<rate>\d{1,3})(?:[.,]0+)?\s*\)?\s*:?\s*" + Amount, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex BaseByRate();

    /// <summary>İlk satır bir etiketse ("e-FATURA", "VKN: ...") ünvan değildir.</summary>
    [GeneratedRegex(@"^(?:e-?FATURA|e-?ARŞİV|FATURA|VKN|TCKN|ETTN|SAYIN)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, Timeout)]
    private static partial Regex Label();
}
