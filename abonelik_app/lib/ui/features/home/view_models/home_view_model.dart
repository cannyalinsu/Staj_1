import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../domain/models/subscription.dart';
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

enum UpcomingSection { thisWeek, thisMonth, later }

/// Ayın bir günü için şerit işareti.
class DayMark {
  const DayMark({required this.day, required this.amountMinor, this.count = 0});

  final int day;

  /// O gün ana para biriminde ödenecek toplam (kuruş).
  final double amountMinor;

  /// O gün ödenecek abonelik sayısı (her para biriminde).
  final int count;
}

/// Ana ekran: bu ayın toplamı, ay şeridi ve yaklaşan ödemeler.
class HomeViewModel extends ChangeNotifier {
  HomeViewModel({
    required this._repository,
    required this._preferences,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _repository.addListener(load);
    _preferences.addListener(_recompute);
    load();
  }

  final SubscriptionRepository _repository;
  final Preferences _preferences;
  final DateTime Function() _clock;

  List<Subscription> _subscriptions = const [];
  bool _disposed = false;
  bool _loading = true;
  bool get loading => _loading;
  bool get isEmpty => _subscriptions.isEmpty;
  int get count => _subscriptions.length;

  String get mainCurrency => _preferences.mainCurrency;

  late DateTime _today;
  DateTime get today => _today;

  List<UpcomingPayment> _upcoming = const [];
  List<UpcomingPayment> get upcoming => _upcoming;

  Map<String, int> _monthTotals = const {};
  Map<String, int> _remainingTotals = const {};
  Map<String, double> _yearlyTotals = const {};
  List<DayMark> _days = const [];

  /// Bu ayın tüm ödemeleri, para birimine göre (kuruş).
  Map<String, int> get monthTotals => _monthTotals;

  /// Bu ay bugünden sonra kalan ödemeler.
  Map<String, int> get remainingTotals => _remainingTotals;

  /// Yıllık maliyet, para birimine göre.
  Map<String, double> get yearlyTotals => _yearlyTotals;

  /// Ayın her günü için işaret (1'den ayın son gününe).
  List<DayMark> get days => _days;

  int get monthTotalMain => _monthTotals[mainCurrency] ?? 0;
  int get remainingMain => _remainingTotals[mainCurrency] ?? 0;
  double get yearlyMain => _yearlyTotals[mainCurrency] ?? 0;

  /// Ana para birimi dışındaki aylık toplamlar.
  Map<String, int> get otherMonthTotals => {
    for (final e in _monthTotals.entries)
      if (e.key != mainCurrency) e.key: e.value,
  };

  UpcomingSection sectionOf(UpcomingPayment p) {
    if (p.daysLeft < 7) return UpcomingSection.thisWeek;
    if (p.date.month == _today.month && p.date.year == _today.year) {
      return UpcomingSection.thisMonth;
    }
    return UpcomingSection.later;
  }

  Future<void> load() async {
    final all = await _repository.getAll();
    if (_disposed) return;
    _subscriptions = all;
    _loading = false;
    _recompute();
  }

  void _recompute() {
    final now = _clock();
    _today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(_today.year, _today.month);
    final monthEnd = DateTime(_today.year, _today.month + 1);
    final daysInMonth = monthEnd.subtract(const Duration(days: 1)).day;

    final upcoming = <UpcomingPayment>[];
    final month = <String, int>{};
    final remaining = <String, int>{};
    final yearly = <String, double>{};
    final dayAmounts = List<double>.filled(daysInMonth, 0);
    final dayCounts = List<int>.filled(daysInMonth, 0);

    for (final s in _subscriptions) {
      final next = s.nextPayment(_today);
      upcoming.add(
        UpcomingPayment(
          subscription: s,
          date: next,
          daysLeft: _daysBetween(_today, next),
        ),
      );
      yearly[s.currency] = (yearly[s.currency] ?? 0) + s.yearlyCostMinor;
      for (final date in s.paymentsBetween(monthStart, monthEnd)) {
        month[s.currency] = (month[s.currency] ?? 0) + s.amountMinor;
        if (!date.isBefore(_today)) {
          remaining[s.currency] = (remaining[s.currency] ?? 0) + s.amountMinor;
        }
        dayCounts[date.day - 1]++;
        if (s.currency == mainCurrency) {
          dayAmounts[date.day - 1] += s.amountMinor;
        }
      }
    }

    upcoming.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.subscription.name.toLowerCase().compareTo(
        b.subscription.name.toLowerCase(),
      );
    });
    _upcoming = upcoming;
    _monthTotals = month;
    _remainingTotals = remaining;
    _yearlyTotals = yearly;
    _days = [
      for (var i = 0; i < daysInMonth; i++)
        DayMark(day: i + 1, amountMinor: dayAmounts[i], count: dayCounts[i]),
    ];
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
    _preferences.removeListener(_recompute);
    super.dispose();
  }
}
