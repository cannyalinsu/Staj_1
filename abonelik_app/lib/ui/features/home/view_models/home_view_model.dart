import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../data/repositories/usage_repository.dart';
import '../../../../domain/models/price_history.dart';
import '../../../../domain/models/savings.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../domain/models/usage_check.dart';
import '../../../core/view_models/preferences.dart';

/// Yaklaşan bir ödeme.
class UpcomingPayment {
  const UpcomingPayment({
    required this.subscription,
    required this.date,
    required this.daysLeft,
  });

  final Subscription subscription;
  final DateTime date;
  final int daysLeft;
}

/// Özet sekmesi: kurtarılan para, bu ayın toplamı ve 30 günlük ödeme fişi.
class HomeViewModel extends ChangeNotifier {
  HomeViewModel({
    required this._repository,
    required this._preferences,
    required this._usage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _repository.addListener(load);
    _usage.addListener(load);
    _preferences.addListener(_recompute);
    load();
  }

  /// Fişte gösterilen gün sayısı.
  static const upcomingDays = 30;

  /// Son iptal günü bu kadar gün içindeyse özet uyarı kartı gösterir.
  static const alertDays = 30;

  List<(Subscription, CancelDeadline)> _alerts = const [];

  /// Yaklaşan son iptal günleri (deneme bitişi, sözleşme), en yakını önce.
  List<(Subscription, CancelDeadline)> get alerts => _alerts;

  final SubscriptionRepository _repository;
  final UsageRepository _usage;
  Set<int> _checkedThisMonth = const {};

  int _pendingChecks = 0;

  /// Bu ay değer kontrolü yapılmamış abonelik sayısı.
  int get pendingChecks => _pendingChecks;

  Map<int, List<AmountEntry>> _history = const {};
  List<PriceTrend> _increases = const [];

  /// Son 12 ayda zamlanan abonelikler, en çok zamlanan önce.
  List<PriceTrend> get increases => _increases;

  /// Zamların yıllık etkisi, para birimine göre (kuruş).
  Map<String, double> get increaseCost {
    final result = <String, double>{};
    for (final t in _increases) {
      final c = t.subscription.currency;
      result[c] = (result[c] ?? 0) + t.extraPerYear;
    }
    return result;
  }

  final Preferences _preferences;
  final DateTime Function() _clock;

  List<Subscription> _all = const [];
  bool _disposed = false;
  bool _loading = true;
  bool get loading => _loading;

  /// Hiç kayıt yok (aktif ya da iptal).
  bool get isEmpty => _all.isEmpty;
  int get activeCount => _all.where((s) => s.isActive).length;

  String get mainCurrency => _preferences.mainCurrency;

  late DateTime _today;
  DateTime get today => _today;

  SavingsSummary _savings = SavingsSummary(const []);
  SavingsSummary get savings => _savings;

  List<UpcomingPayment> _upcoming = const [];

  /// Önümüzdeki [upcomingDays] gündeki ödemeler (haftalıklar birden çok kez).
  List<UpcomingPayment> get upcoming => _upcoming;

  Map<String, int> _upcomingTotals = const {};
  Map<String, int> get upcomingTotals => _upcomingTotals;

  Map<String, int> _monthTotals = const {};
  Map<String, int> _remainingTotals = const {};
  Map<String, double> _yearlyTotals = const {};

  int get monthTotalMain => _monthTotals[mainCurrency] ?? 0;
  int get remainingMain => _remainingTotals[mainCurrency] ?? 0;
  double get yearlyMain => _yearlyTotals[mainCurrency] ?? 0;

  /// Ana para birimi dışındaki bu ayki toplamlar.
  Map<String, int> get otherMonthTotals => {
    for (final e in _monthTotals.entries)
      if (e.key != mainCurrency) e.key: e.value,
  };

  double get savingsYearlyMain => _savings.yearlyIn(mainCurrency);

  /// Kahraman rakamın para birimi: ana birimde kazanç varsa o, yoksa en
  /// büyük kazancın birimi (ör. ana birim USD ama iptaller TL ise TL).
  String get savingsCurrency {
    if (savingsYearlyMain > 0 || _savings.isEmpty) return mainCurrency;
    return _savings.yearly.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
  }

  Future<void> load() async {
    final all = await _repository.getAll();
    final history = await _repository.allAmountHistory();
    final now = _clock();
    final checked = await _usage.getForMonth(DateTime(now.year, now.month));
    if (_disposed) return;
    _all = all;
    _history = history;
    _checkedThisMonth = {for (final c in checked) c.subscriptionId};
    _loading = false;
    _recompute();
  }

  void _recompute() {
    final now = _clock();
    _today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(_today.year, _today.month);
    final monthEnd = DateTime(_today.year, _today.month + 1);
    final horizon = DateTime(
      _today.year,
      _today.month,
      _today.day + upcomingDays,
    );

    final upcoming = <UpcomingPayment>[];
    final upcomingTotals = <String, int>{};
    final month = <String, int>{};
    final remaining = <String, int>{};
    final yearly = <String, double>{};
    final alerts = <(Subscription, CancelDeadline)>[];
    final increases = <PriceTrend>[];

    for (final s in _all.where((s) => s.isActive)) {
      final deadline = s.cancelDeadline(_today);
      if (deadline != null && deadline.daysLeft(_today) <= alertDays) {
        alerts.add((s, deadline));
      }
      yearly[s.currency] = (yearly[s.currency] ?? 0) + s.costWithinYear(_today);
      final trend = PriceTrend.of(s, _history[s.id] ?? const [], _today);
      if (trend != null && trend.increased) increases.add(trend);
      for (final date in s.paymentsBetween(monthStart, monthEnd)) {
        month[s.currency] = (month[s.currency] ?? 0) + s.amountMinor;
        if (!date.isBefore(_today)) {
          remaining[s.currency] = (remaining[s.currency] ?? 0) + s.amountMinor;
        }
      }
      for (final date in s.paymentsBetween(_today, horizon)) {
        upcoming.add(
          UpcomingPayment(
            subscription: s,
            date: date,
            daysLeft: _daysBetween(_today, date),
          ),
        );
        upcomingTotals[s.currency] =
            (upcomingTotals[s.currency] ?? 0) + s.amountMinor;
      }
    }

    upcoming.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.subscription.name.toLowerCase().compareTo(
        b.subscription.name.toLowerCase(),
      );
    });
    alerts.sort((a, b) => a.$2.date.compareTo(b.$2.date));
    _alerts = alerts;
    increases.sort((a, b) => b.percent.compareTo(a.percent));
    _increases = increases;
    _upcoming = upcoming;
    _upcomingTotals = upcomingTotals;
    _monthTotals = month;
    _remainingTotals = remaining;
    _yearlyTotals = yearly;
    _savings = SavingsSummary(_all);
    _pendingChecks = _all
        .where((s) => needsUsageCheck(s) && !_checkedThisMonth.contains(s.id))
        .length;
    notifyListeners();
  }

  /// Yaz saati geçişlerinden etkilenmeyen gün farkı.
  static int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(load);
    _usage.removeListener(load);
    _preferences.removeListener(_recompute);
    super.dispose();
  }
}
