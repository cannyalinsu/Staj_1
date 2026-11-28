import 'subscription.dart';

/// İptal edilen aboneliklerden kurtarılan para.
///
/// Kazanç "yıllık" sayılır: aboneliğin yıllık maliyeti kadar. Para
/// birimleri toplanmaz; her biri ayrı tutulur (kuruş).
class SavingsSummary {
  SavingsSummary(Iterable<Subscription> subscriptions)
    : cancelled = subscriptions.where((s) => !s.isActive).toList()
        ..sort((a, b) => b.cancelledAt!.compareTo(a.cancelledAt!)) {
    for (final s in cancelled) {
      yearly[s.currency] = (yearly[s.currency] ?? 0) + s.yearlyCostMinor;
    }
  }

  /// İptal edilenler, en yeni en üstte.
  final List<Subscription> cancelled;

  /// Para birimine göre yıllık kazanç (kuruş).
  final Map<String, double> yearly = {};

  int get count => cancelled.length;
  bool get isEmpty => cancelled.isEmpty;

  double yearlyIn(String currency) => yearly[currency] ?? 0;
  double monthlyIn(String currency) => yearlyIn(currency) / 12;

  /// [currency] dışındaki yıllık kazançlar.
  Map<String, double> othersThan(String currency) => {
    for (final e in yearly.entries)
      if (e.key != currency) e.key: e.value,
  };
}
