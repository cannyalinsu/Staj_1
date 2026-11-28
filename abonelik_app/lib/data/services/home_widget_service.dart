import 'dart:async';

import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/subscription.dart';
import '../../l10n/app_strings.dart';
import '../../utils/money.dart';
import '../repositories/subscription_repository.dart';

/// Widget'ta gösterilecek, dile göre biçimlenmiş metinler.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.label,
    required this.amount,
    required this.next,
    required this.locked,
  });

  final String label;
  final String amount;
  final String next;

  /// Pro değilse kilit yazısı; Pro ise boş.
  final String locked;
}

/// Bu ay kalan (ana para biriminde) ve sıradaki ödemeden widget metnini
/// üretir. Pro değilse tutar gizlenir.
WidgetSnapshot buildWidgetSnapshot({
  required List<Subscription> subscriptions,
  required String currency,
  required AppStrings strings,
  required bool isPro,
  required DateTime now,
}) {
  final s = strings;
  final today = DateTime(now.year, now.month, now.day);
  final monthEnd = DateTime(today.year, today.month + 1);
  var remaining = 0;
  (Subscription, DateTime)? next;
  for (final sub in subscriptions) {
    if (!sub.isActive || sub.hasEnded(today)) continue;
    if (sub.currency == currency) {
      remaining +=
          sub.paymentsBetween(today, monthEnd).length * sub.amountMinor;
    }
    final date = sub.nextPayment(today);
    if (next == null || date.isBefore(next.$2)) next = (sub, date);
  }

  var nextText = '';
  if (next case (final sub, final date)) {
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    final when = switch (days) {
      0 => s.today,
      1 => s.tomorrow,
      _ => DateFormat.MMMd(s.localeName).format(date),
    };
    nextText = isPro
        ? '${s.widgetNext}: ${sub.name} · $when · '
              '${formatMoney(sub.amountMinor, sub.currency, s.localeName)}'
        : '${s.widgetNext}: ${sub.name} · $when';
  }

  return WidgetSnapshot(
    label: s.upper(s.leftThisMonth),
    amount: isPro ? formatMoney(remaining, currency, s.localeName) : '•••',
    next: nextText,
    locked: isPro ? '' : s.upper(s.widgetLocked),
  );
}

/// Abonelikler, dil/para birimi ya da Pro durumu değişince ana ekran
/// widget'ını günceller.
class HomeWidgetService {
  HomeWidgetService({
    required SubscriptionRepository repository,
    required this.currency,
    required this.strings,
    required this.isPro,
    required List<Listenable> triggers,
  }) : _repository = repository {
    Listenable.merge([repository, ...triggers]).addListener(_schedule);
  }

  static const _provider = 'com.murekkep.subtrack.SubtrackWidgetProvider';

  final SubscriptionRepository _repository;
  final String Function() currency;
  final AppStrings Function() strings;
  final bool Function() isPro;
  Timer? _debounce;

  /// Art arda değişikliklerde bir kez günceller.
  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), update);
  }

  /// Başlatıcı destekliyorsa widget'ı ana ekrana ekleme isteği gösterir.
  /// Desteklenmiyorsa `false` (kullanıcı elle ekler).
  Future<bool> pin() async {
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(qualifiedAndroidName: _provider);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> update() async {
    try {
      final snapshot = buildWidgetSnapshot(
        subscriptions: await _repository.getAll(),
        currency: currency(),
        strings: strings(),
        isPro: isPro(),
        now: DateTime.now(),
      );
      await HomeWidget.saveWidgetData('label', snapshot.label);
      await HomeWidget.saveWidgetData('amount', snapshot.amount);
      await HomeWidget.saveWidgetData('next', snapshot.next);
      await HomeWidget.saveWidgetData('locked', snapshot.locked);
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
    } catch (_) {
      // Widget eklenmemişse ya da platform yoksa sessizce geç.
    }
  }
}
