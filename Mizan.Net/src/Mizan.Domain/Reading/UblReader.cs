using System.Globalization;
using System.Xml;
using System.Xml.Linq;
using Mizan.Domain.Documents;
using TaxIdRules = Mizan.Domain.TaxIds.TaxId;

namespace Mizan.Domain.Reading;

/// <summary>
/// UBL-TR 1.2 fatura XML'i (e-Fatura, e-Arşiv). Alanlar dosyada açıkça yazılıdır: okunan değer kesindir; yalnız
/// eksik ya da geçersiz alan "kontrol et" olur. Flutter yalnız yazıyor (lib/domain/ubl.dart); ondan çıkan XML
/// burada geri okunur (testler).
/// </summary>
public static class UblReader
{
    private static readonly XNamespace Cac = "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2";
    private static readonly XNamespace Cbc = "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2";
    private static readonly XNamespace Inv = XmlFile.UblInvoiceNamespace;

    /// <summary>KDV'nin UBL-TR vergi kodu.</summary>
    private const string VatCode = "0015";

    /// <summary>UBL-TR fatura değilse ya da bozuksa null.</summary>
    public static ReadResult? Read(byte[] xml)
    {
        ArgumentNullException.ThrowIfNull(xml);
        // Önce derinlik ve kök denetimi (XmlFile.Check): ağaç kurulmadan çok derin XML reddedilir.
        if (XmlFile.Check(xml) is null) return null;
        XElement root;
        try
        {
            using var stream = new MemoryStream(xml, writable: false);
            using var reader = XmlReader.Create(stream, XmlFile.SafeSettings(DocumentFile.MaxXmlBytes));
            root = XDocument.Load(reader).Root!;
        }
        catch (XmlException)
        {
            return null;
        }
        return root.Name == Inv + "Invoice" ? Read(root) : null;
    }

    private static ReadResult Read(XElement inv)
    {
        var uncertain = new HashSet<string>(StringComparer.Ordinal);
        var profile = Text(inv.Element(Cbc + "ProfileID"))?.ToUpperInvariant() ?? "";
        var type = profile.Contains("EARSIV", StringComparison.Ordinal) ? DocType.EArchive : DocType.EInvoice;

        var (sellerId, sellerName) = Party(inv.Element(Cac + "AccountingSupplierParty"));
        var (buyerId, buyerName) = Party(inv.Element(Cac + "AccountingCustomerParty"));
        if (sellerId is null || !TaxIdRules.IsValid(sellerId)) uncertain.Add("taxId");
        if (sellerName is null) uncertain.Add("seller");

        var date = QrReader.ParseDate(Text(inv.Element(Cbc + "IssueDate")));
        if (date is null) uncertain.Add("date");

        var number = Text(inv.Element(Cbc + "ID"));
        if (number is null) uncertain.Add("number");

        // Döviz faturasında tutarlar kurla TL'ye çevrilir; kur yoksa tutar okunmaz.
        var currency = Text(inv.Element(Cbc + "DocumentCurrencyCode"))?.ToUpperInvariant() ?? "TRY";
        decimal? rate = currency == "TRY" ? 1 : Amount(inv.Element(Cac + "PricingExchangeRate")?.Element(Cbc + "CalculationRate"));
        if (currency != "TRY")
        {
            uncertain.Add("total");
            uncertain.Add("lines");
        }
        decimal? Tl(XElement? e) => rate is { } r && Amount(e) is { } a && Math.Abs(a) <= Document.MaxAmount && r is > 0 and < 1_000_000
            ? Money.R2(a * r) : null;

        // Belge düzeyindeki KDV alt toplamları (satır düzeyindekiler değil); aynı oran birleştirilir.
        var lines = inv.Elements(Cac + "TaxTotal").Elements(Cac + "TaxSubtotal")
            .Where(s => Text(s.Element(Cac + "TaxCategory")?.Element(Cac + "TaxScheme")?.Element(Cbc + "TaxTypeCode")) == VatCode)
            .Select(s => (Rate: Percent(s.Element(Cbc + "Percent")), Base: Tl(s.Element(Cbc + "TaxableAmount")), Vat: Tl(s.Element(Cbc + "TaxAmount"))))
            .Where(s => s.Rate is not null && s.Base is not null && s.Vat is not null)
            .GroupBy(s => s.Rate!.Value)
            .OrderBy(g => g.Key)
            .Select(g => new VatLine(g.Key, g.Sum(s => s.Base!.Value), g.Sum(s => s.Vat!.Value)))
            .Where(l => l.Base != 0 || l.Vat != 0)
            .ToList();
        if (lines.Count == 0) uncertain.Add("lines");

        // Tevkifatta ödenecek tutar kesilen KDV kadar azdır; belge toplamı vergiler dahil tutardır (KDV satırlarıyla tutar).
        var money = inv.Element(Cac + "LegalMonetaryTotal");
        var withheld = inv.Elements(Cac + "WithholdingTaxTotal").Any();
        var total = withheld
            ? Tl(money?.Element(Cbc + "TaxInclusiveAmount"))
            : Tl(money?.Element(Cbc + "PayableAmount")) ?? Tl(money?.Element(Cbc + "TaxInclusiveAmount"));
        if (total is null) uncertain.Add("total");

        return new ReadResult(DocSource.Xml)
        {
            Type = type,
            PartyName = sellerName,
            PartyTaxId = sellerId,
            BuyerTaxId = buyerId,
            BuyerName = buyerName,
            Number = number,
            Ettn = Text(inv.Element(Cbc + "UUID")),
            Date = date,
            Lines = lines,
            Total = total,
            Uncertain = uncertain,
        };
    }

    /// <summary>Taraf: VKN ya da TCKN ve ünvan (kişide ad soyad).</summary>
    private static (string? Id, string? Name) Party(XElement? holder)
    {
        var party = holder?.Element(Cac + "Party");
        if (party is null) return (null, null);
        var id = party.Elements(Cac + "PartyIdentification").Elements(Cbc + "ID")
            .Where(e => (string?)e.Attribute("schemeID") is "VKN" or "TCKN")
            .Select(Text).FirstOrDefault(t => t is not null);
        var name = Text(party.Element(Cac + "PartyName")?.Element(Cbc + "Name"));
        if (name is null && party.Element(Cac + "Person") is { } person)
        {
            var full = string.Join(' ', new[] { Text(person.Element(Cbc + "FirstName")), Text(person.Element(Cbc + "FamilyName")) }
                .Where(s => s is not null));
            name = full.Length == 0 ? null : full;
        }
        return (id, name);
    }

    /// <summary>Öğenin yalnız kendi metni; alt öğe metinleri katılmaz (UBL alanında alt öğe olmaz).</summary>
    private static string? Text(XElement? e)
    {
        if (e is null) return null;
        var text = string.Concat(e.Nodes().OfType<XText>().Select(t => t.Value));
        return string.IsNullOrWhiteSpace(text) ? null : text.Trim();
    }

    /// <summary>XML sayısı nokta ondalıklıdır (<c>1255.00</c>).</summary>
    private static decimal? Amount(XElement? e) =>
        decimal.TryParse(Text(e), NumberStyles.AllowDecimalPoint | NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out var d) ? d : null;

    /// <summary>Oran tam sayıdır (<c>20</c> ya da <c>20.00</c>); kesirli oran okunmaz.</summary>
    private static int? Percent(XElement? e) =>
        Amount(e) is { } p && p == decimal.Truncate(p) && p is >= 0 and <= 100 ? (int)p : null;
}
