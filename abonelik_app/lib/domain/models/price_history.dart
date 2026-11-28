import 'subscription.dart';

/// Tutar geçmişinde bir kayıt: o günden itibaren geçerli tutar (sabit
/// aboneliklerde fiyat, değişken faturalarda o dönemin faturası).
class AmountEntry {
  const AmountEntry({required this.date, required this.amountMinor});

  final DateTime date;
  final int amountMinor;

  static String dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Map<String, Object?> toMap(int subscriptionId) => {
    'subscription_id': subscriptionId,
    'amount_minor': amountMinor,
    'date': dateKey(date),
  };

  factory AmountEntry.fromMap(Map<String, Object?> map) => AmountEntry(
    date: DateTime.parse(map['date'] as String),
    amountMinor: map['amount_minor'] as int,
  );

  /// Tarihe göre sıralar; aynı güne ait birden çok kayıttan sonuncusunu
  /// tutar ve tutarı değişmeyen ardışık kayıtları atar.
  static List<AmountEntry> normalize(Iterable<AmountEntry> entries) {
    final byDay = <String, AmountEntry>{};
    for (final e in entries) {
      byDay[dateKey(e.date)] = e;
    }
    final sorted = byDay.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final result = <AmountEntry>[];
    for (final e in sorted) {
      if (result.isEmpty || result.last.amountMinor != e.amountMinor) {
        result.add(e);
      }
    }
    return result;
  }
}

/// Bir aboneliğin son 12 aydaki fiyat değişimi ("zam radarı").
class PriceTrend {
  PriceTrend._({
    required this.subscription,
    required this.baseline,
    required this.since,
  });

  /// Sabit fiyatlı, aktif bir abonelik için son 12 ayın değişimi. Değişken
  /// faturalarda ve hiç değişiklik yoksa `null`.
  static PriceTrend? of(
    Subscription s,
    Iterable<AmountEntry> history,
    DateTime today,
  ) {
    if (s.isVariable || !s.isActive || s.isInstallment) return null;
    final entries = AmountEntry.normalize(history);
    if (entries.length < 2) return null;
    final yearAgo = DateTime(today.year - 1, today.month, today.day);
    // 12 ay önce geçerli olan tutar; abonelik daha yeniyse ilk tutar.
    var base = entries.first;
    for (final e in entries) {
      if (e.date.isAfter(yearAgo)) break;
      base = e;
    }
    if (base.amountMinor == s.amountMinor || base.amountMinor <= 0) {
      return null;
    }
    return PriceTrend._(
      subscription: s,
      baseline: base.amountMinor,
      since: base.date,
    );
  }

  final Subscription subscription;

  /// 12 ay önceki (ya da ilk) tutar.
  final int baseline;
  final DateTime since;

  int get current => subscription.amountMinor;
  bool get increased => current > baseline;

  /// Yüzde değişim (ör. 66.7).
  double get percent => (current - baseline) / baseline * 100;

  /// Fiyat farkının yıllık maliyete etkisi (kuruş; düşüşte eksi).
  double get extraPerYear =>
      subscription.yearlyCostMinor * (current - baseline) / current;
}
