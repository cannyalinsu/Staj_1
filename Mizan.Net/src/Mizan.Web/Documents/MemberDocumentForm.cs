using System.Globalization;
using System.Text.RegularExpressions;
using Mizan.Domain;
using Mizan.Domain.Documents;

namespace Mizan.Web.Documents;

/// <summary>
/// Mükellefin belge formu. Tutarlar Türkçe biçimde yazılır ("1.234,56"); makine kültürüne bırakılmaz.
/// Formda olmayan alanlar (alıcı VKN, Z no, ETTN, fatura kalemleri, adres) belgeden korunur.
/// </summary>
public sealed partial class MemberDocumentForm
{
    /// <summary>Formda en az bu kadar KDV satırı gösterilir (boşlar yok sayılır).</summary>
    public const int VisibleLines = 4;

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    public Guid CompanyId { get; set; }
    public uint Version { get; set; }
    public Direction Direction { get; set; }
    public DocType Type { get; set; } = DocType.Receipt;

    /// <summary>yyyy-MM-dd (tarih alanının biçimi).</summary>
    public string? Date { get; set; }
    public string? PartyName { get; set; }
    public string? PartyTaxId { get; set; }
    public string? Number { get; set; }
    public List<LineInput> Lines { get; set; } = [];
    public string? Total { get; set; }
    public Payment Payment { get; set; } = Payment.Card;
    public Category Category { get; set; } = Category.Other;

    /// <summary>"kaydet" ya da "gonder".</summary>
    public string? Action { get; set; }

    public sealed class LineInput
    {
        public int Rate { get; set; } = 20;
        public string? Base { get; set; }
        public string? Vat { get; set; }
    }

    public static MemberDocumentForm New(Guid companyId) => new() { CompanyId = companyId };

    public static MemberDocumentForm From(Document d, uint version)
    {
        ArgumentNullException.ThrowIfNull(d);
        return new()
        {
            CompanyId = d.CompanyId,
            Version = version,
            Direction = d.Direction,
            Type = d.Type,
            Date = d.Date?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            PartyName = d.PartyName,
            PartyTaxId = d.PartyTaxId,
            Number = d.Number,
            Lines = [.. d.Lines.Select(l => new LineInput { Rate = l.Rate, Base = Format(l.Base), Vat = Format(l.Vat) })],
            Total = d.Total is { } t ? Format(t) : null,
            Payment = d.Payment,
            Category = d.Category,
        };
    }

    /// <summary>Boş satırlar ekler: en az <see cref="VisibleLines"/>, dolu satırlardan sonra bir boş (en çok <see cref="Document.MaxLines"/>).</summary>
    public void Pad()
    {
        Lines = [.. Lines.Take(Document.MaxLines)];
        var want = Math.Min(Document.MaxLines, Math.Max(VisibleLines, Lines.Count(l => !IsEmpty(l)) + 1));
        while (Lines.Count < want) Lines.Add(new LineInput());
    }

    /// <summary>Tutar Türkçe biçimde, para işaretsiz: 1.234,56.</summary>
    public static string Format(decimal value) => value.ToString("#,##0.00", Tr);

    /// <summary>
    /// "1.234,56", "1234,56", "1234" kabul edilir. Nokta yalnız üçlü basamak ayırıcısı olabilir: "12.5" gibi
    /// belirsiz yazım (on iki buçuk mu, yüz yirmi beş mi) reddedilir.
    /// </summary>
    public static bool TryParseAmount(string? text, out decimal? value)
    {
        value = null;
        var t = (text ?? "").Replace(" ", "", StringComparison.Ordinal).Replace("₺", "", StringComparison.Ordinal).Trim();
        if (t.Length == 0) return true;
        if (!AmountPattern().IsMatch(t)) return false;
        var plain = t.Replace(".", "", StringComparison.Ordinal).Replace(',', '.');
        if (!decimal.TryParse(plain, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var v)) return false;
        value = v;
        return true;
    }

    /// <summary>Belge verisine çevirir; hatalar <paramref name="errors"/>'a yazılır, varsa null döner.</summary>
    public DocumentData? ToData(Document? existing, List<string> errors)
    {
        ArgumentNullException.ThrowIfNull(errors);
        DateOnly? date = null;
        if (!string.IsNullOrWhiteSpace(Date))
        {
            if (DateOnly.TryParseExact(Date.Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) date = d;
            else errors.Add("Tarih geçersiz.");
        }

        var taxId = PartyTaxId?.Replace(" ", "", StringComparison.Ordinal);
        if (!string.IsNullOrEmpty(taxId) && (!taxId.All(char.IsAsciiDigit) || taxId.Length is not (10 or 11)))
            errors.Add("Vergi no 10 haneli VKN ya da 11 haneli T.C. kimlik no olmalı.");

        var lines = new List<VatLine>();
        for (var i = 0; i < Lines.Count && i < Document.MaxLines; i++)
        {
            var line = Lines[i];
            if (IsEmpty(line)) continue;
            var okBase = TryParseAmount(line.Base, out var b);
            var okVat = TryParseAmount(line.Vat, out var v);
            if (!okBase || !okVat)
            {
                errors.Add($"{i + 1}. KDV satırındaki tutarı 1.234,56 biçiminde yazın.");
                continue;
            }
            if (b is not { } baseAmount)
            {
                errors.Add($"{i + 1}. KDV satırında matrah boş.");
                continue;
            }
            lines.Add(new VatLine(line.Rate, baseAmount, v ?? Money.R2(baseAmount * line.Rate / 100m)));
        }

        if (!TryParseAmount(Total, out var total)) errors.Add("Toplamı 1.234,56 biçiminde yazın.");
        var typedTotal = total is not null;
        if (total is null && lines.Count > 0) total = Money.R2(lines.Sum(l => l.Gross));

        if (errors.Count > 0) return null;
        var partyName = string.IsNullOrWhiteSpace(PartyName) ? null : PartyName.Trim();
        var number = string.IsNullOrWhiteSpace(Number) ? null : Number.Trim();
        taxId = string.IsNullOrEmpty(taxId) ? null : taxId;

        // Kullanıcının değiştirdiği alanın "emin olunmayan" işareti kalkar; dokunmadığı alanınki kalır (müşavir görür).
        // Satırlardan hesaplanan toplam kullanıcı onayı sayılmaz.
        var uncertain = existing is null ? [] : FieldConfidence.Keep(existing.Uncertain, key => key switch
        {
            "seller" => partyName != existing.PartyName,
            "taxId" => taxId != existing.PartyTaxId,
            "date" => date != existing.Date,
            "number" => number != existing.Number,
            "total" => typedTotal && total != existing.Total,
            "lines" => !lines.SequenceEqual(existing.Lines),
            _ => false,
        });
        return new DocumentData(Direction, Type, partyName, taxId, existing?.BuyerTaxId, number, existing?.ZNo, existing?.Ettn,
            date, lines, total, Payment, Category, Uncertain: uncertain, Items: existing?.Items.ToList(),
            PartyAddress: existing?.PartyAddress, PartyTaxOffice: existing?.PartyTaxOffice);
    }

    /// <summary>Alanın formda gösterilecek güveni (yeni belgede işaretsiz).</summary>
    public static Confidence ConfidenceOf(Document? doc, string key) => doc is null ? Confidence.None : FieldConfidence.Of(doc, key);

    private static bool IsEmpty(LineInput l) => string.IsNullOrWhiteSpace(l.Base) && string.IsNullOrWhiteSpace(l.Vat);

    [GeneratedRegex(@"^(\d{1,3}(\.\d{3})+|\d+)(,\d{1,2})?$")]
    private static partial Regex AmountPattern();
}
