import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:subtrack/data/repositories/subscription_repository.dart';
import 'package:subtrack/data/repositories/usage_repository.dart';
import 'package:subtrack/data/services/reminder_service.dart';
import 'package:subtrack/data/services/settings_service.dart';
import 'package:subtrack/domain/models/price_history.dart';
import 'package:subtrack/domain/models/subscription.dart';
import 'package:subtrack/domain/models/usage_check.dart';

/// Bellekte çalışan sahte depo.
class FakeSubscriptionRepository extends SubscriptionRepository {
  final items = <int, Subscription>{};
  var _nextId = 1;

  @override
  Future<List<Subscription>> getAll() async => items.values.toList();

  @override
  Future<Subscription?> getById(int id) async => items[id];

  @override
  Future<Subscription> save(Subscription subscription) async {
    final saved = subscription.id == null
        ? subscription.copyWith(id: _nextId++)
        : subscription;
    items[saved.id!] = saved;
    notifyListeners();
    return saved;
  }

  @override
  Future<void> delete(int id) async {
    items.remove(id);
    notifyListeners();
  }

  @override
  Future<void> resyncReminders() async {}

  final history = <int, List<AmountEntry>>{};

  @override
  Future<List<AmountEntry>> amountHistory(int id) async => history[id] ?? [];

  @override
  Future<Map<int, List<AmountEntry>>> allAmountHistory() async => history;

  @override
  Future<void> recordAmount(int id, int amountMinor, DateTime date) async {
    (history[id] ??= []).add(AmountEntry(date: date, amountMinor: amountMinor));
    final latest = AmountEntry.normalize(history[id]!).last;
    items[id] = items[id]!.copyWith(amountMinor: latest.amountMinor);
    notifyListeners();
  }
}

class FakeReminderService implements ReminderService {
  final synced = <int>[];
  final cancelled = <int>[];

  @override
  Stream<int> get taps => const Stream.empty();

  @override
  int? get launchedSubscriptionId => null;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> sync(Subscription subscription) async =>
      synced.add(subscription.id!);

  @override
  Future<void> cancel(int subscriptionId) async =>
      cancelled.add(subscriptionId);

  bool? valueCheckEnabled;

  @override
  Future<void> scheduleValueCheck({required bool enabled}) async =>
      valueCheckEnabled = enabled;
}

/// Bellekte çalışan ayar deposu.
class FakeSettingsService extends SettingsService {
  FakeSettingsService() : super(_NoPrefs());

  final values = <String, String?>{};

  @override
  Future<String?> getThemeMode() async => values['theme'];
  @override
  Future<void> setThemeMode(String value) async => values['theme'] = value;
  @override
  Future<String?> getLanguage() async => values['language'];
  @override
  Future<void> setLanguage(String? value) async => values['language'] = value;
  @override
  Future<String?> getMainCurrency() async => values['currency'];
  @override
  Future<void> setMainCurrency(String value) async =>
      values['currency'] = value;
}

class _NoPrefs implements SharedPreferencesAsync {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Sahte ayarlar gerçek depoya erişmemeli.');
}

Subscription sub({
  int? id,
  String name = 'Netflix',
  int amount = 1000,
  String currency = 'EUR',
  CycleUnit unit = CycleUnit.month,
  int count = 1,
  required DateTime start,
}) => Subscription(
  id: id,
  name: name,
  amountMinor: amount,
  currency: currency,
  cycleUnit: unit,
  cycleCount: count,
  startDate: start,
);

/// Bellekte çalışan değer kontrolü deposu.
class FakeUsageRepository extends UsageRepository {
  final checks = <UsageCheck>[];

  @override
  Future<List<UsageCheck>> getForMonth(DateTime month) async => [
    for (final c in checks)
      if (UsageCheck.monthKey(c.month) == UsageCheck.monthKey(month)) c,
  ];

  @override
  Future<Map<int, UsageCheck>> latestBySubscription() async {
    final sorted = [...checks]..sort((a, b) => a.month.compareTo(b.month));
    return {for (final c in sorted) c.subscriptionId: c};
  }

  @override
  Future<void> save(UsageCheck check) async {
    checks.removeWhere(
      (c) =>
          c.subscriptionId == check.subscriptionId &&
          UsageCheck.monthKey(c.month) == UsageCheck.monthKey(check.month),
    );
    checks.add(check);
    notifyListeners();
  }
}
