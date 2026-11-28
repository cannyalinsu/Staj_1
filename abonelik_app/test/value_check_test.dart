import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subtrack/domain/models/subscription.dart';
import 'package:subtrack/domain/models/usage_check.dart';
import 'package:subtrack/ui/core/view_models/preferences.dart';
import 'package:subtrack/ui/features/home/view_models/home_view_model.dart';
import 'package:subtrack/ui/features/subscriptions/view_models/subscriptions_view_model.dart';
import 'package:subtrack/ui/features/value_check/view_models/value_check_view_model.dart';

import 'testing/fakes.dart';

void main() {
  late FakeSubscriptionRepository repo;
  late FakeUsageRepository usage;
  final today = DateTime(2026, 11, 28);

  setUp(() async {
    repo = FakeSubscriptionRepository();
    usage = FakeUsageRepository();
    await repo.save(sub(name: 'Netflix', amount: 1000, start: DateTime(2026)));
    await repo.save(sub(name: 'Gym', amount: 3000, start: DateTime(2026)));
    // Kira değer kontrolüne girmez.
    await repo.save(
      sub(
        name: 'Miete',
        amount: 90000,
        start: DateTime(2026),
      ).copyWith(category: SubscriptionCategory.housing),
    );
  });

  ValueCheckViewModel create() => ValueCheckViewModel(
    subscriptions: repo,
    usage: usage,
    clock: () => today,
  );

  test('sıra: kontrol gerekenler, pahalıdan ucuza; kira yok', () async {
    final vm = create();
    await pumpEventQueue();
    expect(vm.total, 2);
    expect(vm.current!.name, 'Gym');
    expect(vm.canDecide, isFalse);
  });

  test('kullanım başına maliyet ve kararlar kaydedilir', () async {
    final vm = create();
    await pumpEventQueue();

    vm.pick(UsageBucket.few);
    expect(vm.perUseMinor, 1500); // 30 € / 2 kullanım
    vm.pick(UsageBucket.none);
    expect(vm.perUseMinor, isNull);
    await vm.decide(UsageDecision.cancel);

    expect(vm.current!.name, 'Netflix');
    expect(vm.bucket, isNull);
    vm.pick(UsageBucket.many);
    await vm.decide(UsageDecision.keep);

    expect(vm.done, isTrue);
    expect(vm.cancelYearly, {'EUR': 36000});
    expect(vm.toCancel.map((s) => s.name), ['Gym']);
    expect(usage.checks, hasLength(2));
    expect(usage.checks.first.unused, isTrue);
    expect(usage.checks.first.month, DateTime(2026, 11));

    // Aynı ay tekrar açılınca sorulacak bir şey kalmaz.
    final again = create();
    await pumpEventQueue();
    expect(again.total, 0);
    expect(again.done, isTrue);
  });

  test('özet bekleyen sayıyı, liste kullanılmayanı gösterir', () async {
    final settings = FakeSettingsService()..values['currency'] = 'EUR';
    final prefs = Preferences(
      settings: settings,
      deviceLocale: const Locale('de'),
    );
    await prefs.load();
    final home = HomeViewModel(
      repository: repo,
      preferences: prefs,
      usage: usage,
      clock: () => today,
    );
    final list = SubscriptionsViewModel(
      repository: repo,
      preferences: prefs,
      usage: usage,
      clock: () => today,
    );
    await pumpEventQueue();
    expect(home.pendingChecks, 2);

    final gym = repo.items.values.firstWhere((s) => s.name == 'Gym');
    await usage.save(
      UsageCheck(
        subscriptionId: gym.id!,
        month: DateTime(2026, 11),
        bucket: UsageBucket.none,
        decision: UsageDecision.later,
      ),
    );
    await pumpEventQueue();
    expect(home.pendingChecks, 1);
    expect(list.isUnused(gym), isTrue);
    final netflix = repo.items.values.firstWhere((s) => s.name == 'Netflix');
    expect(list.isUnused(netflix), isFalse);
    home.dispose();
    list.dispose();
  });

  test('ay kaydı veritabanı satırına yazılıp okunur', () {
    final check = UsageCheck(
      subscriptionId: 4,
      month: DateTime(2026, 3),
      bucket: UsageBucket.some,
      decision: UsageDecision.keep,
    );
    final map = check.toMap();
    expect(map['month'], '2026-03');
    final back = UsageCheck.fromMap(map);
    expect(back.month, DateTime(2026, 3));
    expect(back.bucket, UsageBucket.some);
  });
}
