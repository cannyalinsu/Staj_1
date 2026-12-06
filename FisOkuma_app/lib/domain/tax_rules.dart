/// Yıla bağlı oran ve hadler. Kaynak ve durumları: MUHASEBE_BILGI.md §6.
/// Her 1 Ocak'ta yeni yıl eklenir; belge tarihine göre doğru yıl seçilir.
class TaxRules {
  const TaxRules({
    required this.year,
    required this.invoiceLimit,
    required this.fixtureLimit,
    this.vatRates = const {0, 1, 10, 20},
    this.carExpenseRatio = 0.70,
    this.babsLimit = 5000,
  });

  final int year;

  /// VUK 232: bunu aşan alım fişle değil faturayla belgelenir.
  final double invoiceLimit;

  /// VUK 313: altındaki demirbaş doğrudan gider yazılır.
  final double fixtureLimit;
  final Set<int> vatRates;

  /// GVK 40/5: binek otomobil giderinin gider yazılabilen oranı.
  final double carExpenseRatio;

  /// Form Ba/Bs: aynı kişiden aylık KDV hariç bu tutar ve üstü. 2026 durumu teyit edilmedi.
  final double babsLimit;

  static const _byYear = {
    2025: TaxRules(year: 2025, invoiceLimit: 9900, fixtureLimit: 9900),
    2026: TaxRules(year: 2026, invoiceLimit: 12000, fixtureLimit: 12000),
  };

  static TaxRules forDate(DateTime? date) {
    final y = (date ?? DateTime.now()).year;
    if (_byYear.containsKey(y)) return _byYear[y]!;
    final years = _byYear.keys.toList()..sort();
    return _byYear[y < years.first ? years.first : years.last]!;
  }
}
