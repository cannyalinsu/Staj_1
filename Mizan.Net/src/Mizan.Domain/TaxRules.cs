namespace Mizan.Domain;

/// <summary>
/// Yıla bağlı oran ve hadler (Flutter: lib/domain/tax_rules.dart, kaynak MUHASEBE_BILGI.md §6).
/// Her 1 Ocak'ta yeni yıl eklenir; belge tarihine göre doğru yıl seçilir.
/// </summary>
public sealed record TaxRules(int Year, decimal InvoiceLimit, decimal FixtureLimit)
{
    private static readonly IReadOnlyDictionary<int, TaxRules> ByYear = new Dictionary<int, TaxRules>
    {
        [2025] = new(2025, InvoiceLimit: 9_900m, FixtureLimit: 9_900m),
        [2026] = new(2026, InvoiceLimit: 12_000m, FixtureLimit: 12_000m),
    };

    /// <summary>Geçerli KDV oranları.</summary>
    public IReadOnlySet<int> VatRates { get; init; } = new HashSet<int> { 0, 1, 10, 20 };

    /// <summary>GVK 40/5: binek otomobil giderinin gider yazılabilen oranı.</summary>
    public decimal CarExpenseRatio { get; init; } = 0.70m;

    /// <summary>Form Ba/Bs: aynı kişiden aylık KDV hariç bu tutar ve üstü. 2026 durumu teyit edilmedi.</summary>
    public decimal BabsLimit { get; init; } = 5_000m;

    /// <summary>Tablodaki yıl; yoksa en yakın uç yıl (eski belge ilk yıla, ileri yıl son yıla).</summary>
    public static TaxRules ForYear(int year)
    {
        if (ByYear.TryGetValue(year, out var rules)) return rules;
        var years = ByYear.Keys.Order().ToList();
        return ByYear[year < years[0] ? years[0] : years[^1]];
    }
}
