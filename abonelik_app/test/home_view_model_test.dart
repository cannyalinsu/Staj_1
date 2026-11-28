import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subtrack/domain/models/subscription.dart';
import 'package:subtrack/ui/core/view_models/preferences.dart';
import 'package:subtrack/ui/features/home/view_models/home_view_model.dart';

import 'testing/fakes.dart';

void main() {
  late FakeSubscriptionRepository repo;
  late Preferences prefs;
  final today = DateTime(2026, 11, 28);

  setUp(() async {
    repo = FakeSubscriptionRepository();
    final settings = FakeSettingsService()..values['currency'] = 'EUR';
    prefs = Preferences(settings: settings, deviceLocale: const Locale('de'));
    await prefs.load();
  });

  Future<HomeViewModel> create() async {
    final vm = HomeViewModel(
      repository: repo,
      preferences: prefs,
      clock: () => today,
    );
    await pumpEventQueue();
    return vm;
  }

  test('bu ayın toplamı, kalanı ve sıralama', () async {
    await repo.save(
      sub(name: 'Miete', amount: 80000, start: DateTime(2026, 1, 1)),
    );
    await repo.save(
      sub(name: 'Spotify', amount: 1099, start: DateTime(2026, 3, 30)),
    );
    await repo.save(
      sub(
        name: 'Gym',
        amount: 500,
        unit: CycleUnit.week,
        start: DateTime(2026, 11, 3),
      ),
    );
    await repo.save(
      sub(
        name: 'Netflix',
        amount: 999,
        currency: 'USD',
        start: DateTime(2026, 2, 28),
      ),
    );
    final vm = await create();

    // Kira 1'inde, Spotify 30'unda, spor 3/10/17/24 (4 kez).
    expect(vm.monthTotalMain, 80000 + 1099 + 4 * 500);
    expect(vm.remainingMain, 1099);
    expect(vm.otherMonthTotals, {'USD': 999});
    expect(vm.days[0].amountMinor, 80000);
    expect(vm.days[27].count, 1); // Netflix (USD) bugün.

    expect(vm.upcoming.map((p) => p.subscription.name), [
      'Netflix',
      'Spotify',
      'Gym',
      'Miete',
    ]);
    expect(vm.upcoming.first.daysLeft, 0);
    expect(vm.sectionOf(vm.upcoming[1]), UpcomingSection.thisWeek);
    // Kira ve spor 1 Aralık: 3 gün sonra, yine "bu hafta".
    expect(vm.sectionOf(vm.upcoming.last), UpcomingSection.thisWeek);
    vm.dispose();
  });

  test('depo değişince yenilenir', () async {
    final vm = await create();
    expect(vm.isEmpty, isTrue);
    await repo.save(sub(start: DateTime(2026, 12, 5)));
    await pumpEventQueue();
    expect(vm.count, 1);
    expect(vm.upcoming.single.daysLeft, 7);
    expect(vm.sectionOf(vm.upcoming.single), UpcomingSection.later);
    vm.dispose();
  });

  test('ana para birimi değişince özet o birime geçer', () async {
    await repo.save(
      sub(amount: 999, currency: 'USD', start: DateTime(2026, 11, 2)),
    );
    final vm = await create();
    expect(vm.monthTotalMain, 0);
    await prefs.setMainCurrency('USD');
    expect(vm.monthTotalMain, 999);
    vm.dispose();
  });
}
