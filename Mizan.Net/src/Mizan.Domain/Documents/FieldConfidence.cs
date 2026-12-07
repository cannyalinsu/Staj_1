namespace Mizan.Domain.Documents;

/// <summary>Okunan bir alana ne kadar güvenilir.</summary>
public enum Confidence
{
    /// <summary>Elle girilmiş: okuma yok, işaret gösterilmez.</summary>
    None,

    /// <summary>Okundu ve okuyucu şüphelenmedi (yeşil).</summary>
    Sure,

    /// <summary>Okundu ama emin olunmadı: belgeyle karşılaştırılmalı (sarı).</summary>
    Unsure,

    /// <summary>Okunamadı: elle girilmeli (kırmızı).</summary>
    Missing,
}

/// <summary>
/// Belgenin alanlarının okuma güveni. Ayrıca saklanmaz: kaynaktan, <see cref="Document.Uncertain"/> işaretlerinden
/// ve değerin varlığından çıkar. Kullanıcı bir alanı değiştirince işareti kalkar (Flutter doc_view_model).
/// </summary>
public static class FieldConfidence
{
    /// <summary>Formda gösterilen sırayla alan adları (<see cref="Document.UncertainKeys"/>).</summary>
    public static readonly IReadOnlyList<string> Keys = ["date", "number", "seller", "taxId", "lines", "total"];

    public static Confidence Of(Document doc, string key)
    {
        ArgumentNullException.ThrowIfNull(doc);
        return Of(doc.Source, doc.Uncertain.Contains(key), HasValue(doc, key));
    }

    /// <summary>
    /// İşaretli alan: değer varsa sarı, yoksa kırmızı. İşaretsiz alan: elle girilmiş belgede işaretsiz, okunan
    /// belgede değer varsa yeşil, yoksa kırmızı.
    /// </summary>
    public static Confidence Of(DocSource source, bool flagged, bool hasValue) => (flagged, hasValue) switch
    {
        (true, true) => Confidence.Unsure,
        (true, false) => Confidence.Missing,
        _ when source == DocSource.Manual => Confidence.None,
        (false, true) => Confidence.Sure,
        (false, false) => Confidence.Missing,
    };

    public static bool HasValue(Document doc, string key)
    {
        ArgumentNullException.ThrowIfNull(doc);
        return key switch
        {
            "seller" => !string.IsNullOrWhiteSpace(doc.PartyName),
            "taxId" => doc.PartyTaxId is not null,
            "date" => doc.Date is not null,
            "number" => doc.Number is not null || doc.ZNo is not null,
            "total" => doc.Total is not null,
            "lines" => doc.Lines.Count > 0,
            _ => throw new ArgumentOutOfRangeException(nameof(key), key, "Bilinmeyen alan adı."),
        };
    }

    /// <summary>Sarı ve kırmızı alan sayısı (liste ve kuyruk özetleri için).</summary>
    public static (int Unsure, int Missing) Count(Document doc)
    {
        var levels = Keys.Select(k => Of(doc, k)).ToList();
        return (levels.Count(l => l == Confidence.Unsure), levels.Count(l => l == Confidence.Missing));
    }

    /// <summary>
    /// Kayıtta kalacak işaretler: kullanıcının değiştirdiği alanın işareti kalkar, değiştirmediği alanınki kalır.
    /// </summary>
    public static IReadOnlyList<string> Keep(IEnumerable<string> flagged, Func<string, bool> changed)
    {
        ArgumentNullException.ThrowIfNull(flagged);
        ArgumentNullException.ThrowIfNull(changed);
        return [.. flagged.Where(k => !changed(k)).Distinct(StringComparer.Ordinal).Order(StringComparer.Ordinal)];
    }
}
