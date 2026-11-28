import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:subtrack/data/services/entitlement_service.dart';
import 'package:subtrack/data/services/home_widget_service.dart';
import 'package:subtrack/l10n/app_strings.dart';
import 'package:subtrack/ui/core/view_models/pro_status.dart';

import 'testing/fakes.dart';

class _FakeEntitlements implements EntitlementService {
  final _changes = StreamController<bool>.broadcast();
  bool pro = false;
  ProPlan? bought;

  void setPro(bool value) {
    pro = value;
    _changes.add(value);
  }

  @override
  bool get isPro => pro;

  @override
  Stream<bool> get changes => _changes.stream;

  @override
  Future<void> init() async {}

  @override
  Future<List<ProProduct>> products() async => const [
    ProProduct(plan: ProPlan.yearly, price: '€19.99'),
    ProProduct(plan: ProPlan.lifetime, price: '€39.99'),
  ];

  @override
  Future<bool> buy(ProPlan plan) async {
    bought = plan;
    return true;
  }

  @override
  Future<void> restore() async {}
}

void main() {
  setUpAll(initializeDateFormatting);

  test('ücretsiz sürüm 7 abonelikte durur, Pro sınırsız', () async {
    final entitlements = _FakeEntitlements();
    final status = ProStatus(entitlements: entitlements);
    expect(status.canAdd(6), isTrue);
    expect(status.canAdd(7), isFalse);

    var notified = 0;
    status.addListener(() => notified++);
    entitlements.setPro(true);
    await pumpEventQueue();
    expect(notified, greaterThan(0));
    expect(status.canAdd(100), isTrue);
    status.dispose();
  });

  test('planlar yüklenir, satın alma seçilen planla başlar', () async {
    final entitlements = _FakeEntitlements();
    final status = ProStatus(entitlements: entitlements);
    await status.loadProducts();
    expect(status.products.map((p) => p.plan), [
      ProPlan.yearly,
      ProPlan.lifetime,
    ]);
    expect(await status.buy(ProPlan.lifetime), isTrue);
    expect(entitlements.bought, ProPlan.lifetime);
    expect(ProPlan.fromId('subtrack_pro_yearly'), ProPlan.yearly);
    expect(ProPlan.fromId('başka'), isNull);
    status.dispose();
  });

  group('widget metni', () {
    final now = DateTime(2026, 11, 28, 9);
    final subs = [
      sub(id: 1, name: 'Netflix', amount: 999, start: DateTime(2026, 1, 29)),
      sub(id: 2, name: 'Gym', amount: 3000, start: DateTime(2026, 1, 30)),
      sub(
        id: 3,
        name: 'Alt',
        amount: 500,
        start: DateTime(2026, 1, 28),
      ).copyWith(cancelledAt: () => DateTime(2026, 10)),
    ];

    test('Pro: kalan tutar ve sıradaki ödeme', () {
      final w = buildWidgetSnapshot(
        subscriptions: subs,
        currency: 'EUR',
        strings: const AppStringsEn(),
        isPro: true,
        now: now,
      );
      expect(w.label, 'LEFT THIS MONTH');
      expect(w.amount, '€39.99');
      expect(w.next, 'Next: Netflix · Tomorrow · €9.99');
      expect(w.locked, isEmpty);
    });

    test('ücretsiz: tutarlar gizli, kilit yazısı var', () {
      final w = buildWidgetSnapshot(
        subscriptions: subs,
        currency: 'EUR',
        strings: const AppStringsTr(),
        isPro: false,
        now: now,
      );
      expect(w.amount, '•••');
      expect(w.next, 'Sonraki: Netflix · Yarın');
      expect(w.locked, 'WİDGET PRO İLE AÇILIR');
    });
  });
}
