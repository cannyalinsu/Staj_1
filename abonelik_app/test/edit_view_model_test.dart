import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:subtrack/domain/models/subscription.dart';
import 'package:subtrack/ui/features/edit/view_models/edit_view_model.dart';

import 'testing/fakes.dart';

void main() {
  late FakeSubscriptionRepository repo;

  setUpAll(initializeDateFormatting);
  setUp(() => repo = FakeSubscriptionRepository());

  EditViewModel create({int? id}) => EditViewModel(
    repository: repo,
    defaultCurrency: 'TRY',
    locale: 'tr',
    subscriptionId: id,
    clock: () => DateTime(2026, 11, 28),
  );

  test('boş ad ve tutarla kaydetmez, hata gösterir', () async {
    final vm = create();
    await pumpEventQueue();
    expect(vm.nameError, isNull);
    expect(await vm.save(), isFalse);
    expect(vm.nameError, isNotNull);
    expect(vm.amountError, isNotNull);
    expect(repo.items, isEmpty);
  });

  test('yeni abonelik kaydedilir', () async {
    final vm = create();
    await pumpEventQueue();
    vm
      ..setName(' YouTube Premium ')
      ..setAmount('57,99')
      ..setPreset(CyclePreset.yearly);
    expect(await vm.save(), isTrue);
    final saved = repo.items.values.single;
    expect(saved.name, 'YouTube Premium');
    expect(saved.amountMinor, 5799);
    expect(saved.currency, 'TRY');
    expect(saved.cycleUnit, CycleUnit.year);
    expect(saved.startDate, DateTime(2026, 11, 28));
  });

  test('var olan kayıt yüklenir ve özel döngü korunur', () async {
    final s = await repo.save(
      sub(amount: 12990, count: 3, start: DateTime(2026)),
    );
    final vm = create(id: s.id);
    await pumpEventQueue();
    expect(vm.initialName, 'Netflix');
    expect(vm.initialAmount, '129,90');
    expect(vm.preset, CyclePreset.custom);
    expect(vm.cycleCount, 3);
    expect(vm.nextPayment, DateTime(2027, 1, 1));
  });
}
