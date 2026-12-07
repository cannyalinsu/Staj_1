using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using Mizan.Domain.Documents;
using TaxIdRules = Mizan.Domain.TaxIds.TaxId;

namespace Mizan.Domain.Reading;

/// <summary>GİB e-belge karekodu (JSON). Flutter: lib/domain/qr_parser.dart; aynı girdi aynı sonucu vermeli.</summary>
public static partial class QrReader
{
    /// <summary>Gerçek karekod 1 KB'ı geçmez; daha uzun metin karekod sayılmaz.</summary>
    public const int MaxLength = 8 * 1024;

    /// <summary>Karekod değilse null.</summary>
    public static ReadResult? Parse(string? raw)
    {
        var text = raw?.Trim();
        if (string.IsNullOrEmpty(text) || text.Length > MaxLength || text[0] != '{') return null;

        // Anahtarları sadeleştir: "hesaplanankdv (8)" -> "hesaplanankdv(8)". Anahtarlar ASCII; Dart'taki
        // toLowerCase ile aynı sonuç için kültürsüz küçültülür. Aynı anahtar iki kez gelirse sonuncusu geçer.
        var m = new Dictionary<string, string>(StringComparer.Ordinal);
        try
        {
            using var json = JsonDocument.Parse(text, new JsonDocumentOptions { MaxDepth = 8 });
            if (json.RootElement.ValueKind != JsonValueKind.Object) return null;
            foreach (var p in json.RootElement.EnumerateObject())
                m[p.Name.ToLowerInvariant().Replace(" ", "", StringComparison.Ordinal)] = Value(p.Value).Trim();
        }
        catch (JsonException)
        {
            return null;
        }

        if (!m.ContainsKey("vkntckn") && !m.ContainsKey("ettn")) return null;

        decimal? Amount(string k) =>
            m.TryGetValue(k, out var v) && decimal.TryParse(v.Replace(',', '.'), NumberStyles.Float, CultureInfo.InvariantCulture, out var d)
                ? d : null;

        var uncertain = new HashSet<string>(StringComparer.Ordinal) { "seller" }; // ünvan karekodda yok
        var senaryo = m.GetValueOrDefault("senaryo", "").ToUpperInvariant();
        var isSmm = m.ContainsKey("brutucret");

        var type = isSmm ? DocType.Freelance
            : senaryo.Contains("EARSIV", StringComparison.Ordinal) ? DocType.EArchive
            : DocType.EInvoice;

        var lines = new List<VatLine>();
        if (isSmm)
        {
            var gross = Amount("brutucret");
            var vat = Amount("kdvtutari") ?? Amount("tahsilkdv");
            if (gross is { } g)
            {
                var rate = vat is null || g == 0 ? 20 : Percent(vat.Value, g);
                lines.Add(new VatLine(rate, g, vat ?? 0));
            }
        }
        else
        {
            foreach (var k in m.Keys)
            {
                var match = RateKey().Match(k);
                if (!match.Success || !int.TryParse(match.Groups[1].Value, NumberStyles.None, CultureInfo.InvariantCulture, out var rate))
                    continue;
                var @base = Amount(k) ?? 0;
                // Belgeye sığmayan matrahla çarpım taşmasın; böyle satırı ReadResult.ToData zaten atar.
                var vat = Amount(string.Create(CultureInfo.InvariantCulture, $"hesaplanankdv({rate})"))
                    ?? (Math.Abs(@base) <= Document.MaxAmount ? Money.R2(@base * rate / 100) : 0);
                if (@base == 0 && vat == 0) continue;
                lines.Add(new VatLine(rate, @base, vat));
            }
            lines = [.. lines.OrderBy(l => l.Rate)];
        }

        var seller = m.GetValueOrDefault("vkntckn");
        if (seller is null || !TaxIdRules.IsValid(seller)) uncertain.Add("taxId");

        var date = ParseDate(m.GetValueOrDefault("tarih"));
        if (date is null) uncertain.Add("date");

        var total = isSmm ? Amount("tahsilat") ?? Amount("netucret") : Amount("odenecek") ?? Amount("vergidahil");
        if (total is null) uncertain.Add("total");

        return new ReadResult(DocSource.Qr)
        {
            Type = type,
            PartyTaxId = seller,
            BuyerTaxId = m.GetValueOrDefault("avkntckn"),
            Number = m.GetValueOrDefault("no"),
            Ettn = m.GetValueOrDefault("ettn"),
            Date = date,
            Lines = lines,
            Total = total,
            Category = isSmm ? Category.Service : null,
            Uncertain = uncertain,
        };
    }

    /// <summary>Dart'taki <c>'${value}'</c>: metin olduğu gibi, sayı ve diğerleri yazıldığı gibi.</summary>
    private static string Value(JsonElement e) => e.ValueKind == JsonValueKind.String ? e.GetString() ?? "" : e.GetRawText();

    /// <summary>Karekod tarihi <c>2026-12-02</c>; saatli ISO biçim de kabul edilir.</summary>
    internal static DateOnly? ParseDate(string? s)
    {
        if (string.IsNullOrWhiteSpace(s)) return null;
        if (DateOnly.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) return d;
        return DateTime.TryParse(s, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var t) && s.Length >= 10 && s[4] == '-'
            ? DateOnly.FromDateTime(t) : null;
    }

    /// <summary>KDV'nin brüte oranı (yüzde). %1000'i aşan oran anlamsız: -1 döner, satır atılır (bölme taşmasın).</summary>
    private static int Percent(decimal vat, decimal gross) =>
        Math.Abs(vat) / 10 > Math.Abs(gross) ? -1 : (int)Math.Round(vat / gross * 100, MidpointRounding.AwayFromZero);

    [GeneratedRegex(@"^kdvmatrah\((\d{1,3})\)$", RegexOptions.CultureInvariant, 250)]
    private static partial Regex RateKey();
}
