import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:subtrack/data/services/database_service.dart';
import 'package:subtrack/domain/models/subscription.dart';
import 'package:subtrack/ui/core/view_models/preferences.dart';
import 'package:subtrack/ui/features/edit/view_models/edit_view_model.dart';
import 'package:subtrack/ui/features/subscriptions/view_models/subscriptions_view_model.dart';

import 'testing/fakes.dart';

void main() {
  late FakeSubscriptionRepository repo;
  final today = DateTime(2026, 11, 28);

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
  });
  setUp(() => repo = FakeSubscriptionRepository());

  EditViewModel edit(int id) => EditViewModel(
    repository: repo,
    defaultCurrency: 'EUR',
    locale: 'en',
    subscriptionId: id,
    clock: () => today,
  );

  test(
    'iptal ettim → bugünün tarihiyle işaretlenir, geri alınabilir',
    () async {
      final s = await repo.save(sub(start: DateTime(2026, 1, 5)));
      final vm = edit(s.id!);
      await pumpEventQueue();
      expect(vm.isCancelled, isFalse);

      expect(await vm.markCancelled(), isTrue);
      expect(repo.items[s.id]!.cancelledAt, today);

      final again = edit(s.id!);
      await pumpEventQueue();
      expect(again.isCancelled, isTrue);
      expect(await again.reactivate(), isTrue);
      expect(repo.items[s.id]!.isActive, isTrue);
    },
  );

  test('geçersiz kayıtta iptal işareti kalmaz', () async {
    final s = await repo.save(sub(start: DateTime(2026, 1, 5)));
    final vm = edit(s.id!);
    await pumpEventQueue();
    vm.setName('  ');
    expect(await vm.markCancelled(), isFalse);
    expect(vm.isCancelled, isFalse);
    expect(repo.items[s.id]!.isActive, isTrue);
  });

  test('abonelikler: aktifler pahalıdan ucuza, iptaller ayrı', () async {
    await repo.save(sub(name: 'A', amount: 500, start: DateTime(2026)));
    await repo.save(
      sub(
        name: 'B',
        amount: 12000,
        unit: CycleUnit.year,
        start: DateTime(2026),
      ),
    );
    await repo.save(sub(name: 'C', amount: 2000, start: DateTime(2026)));
    await repo.save(
      sub(name: 'D', amount: 9000, currency: 'USD', start: DateTime(2026)),
    );
    await repo.save(
      sub(
        name: 'E',
        start: DateTime(2026),
      ).copyWith(cancelledAt: () => DateTime(2026, 10, 1)),
    );
    final settings = FakeSettingsService()..values['currency'] = 'EUR';
    final prefs = Preferences(
      settings: settings,
      deviceLocale: const Locale('de'),
    );
    await prefs.load();
    final vm = SubscriptionsViewModel(
      repository: repo,
      preferences: prefs,
      clock: () => today,
    );
    await pumpEventQueue();
    // B yıllık 120 € = aylık 10 €; USD olan D en sonda.
    expect(vm.active.map((s) => s.name), ['C', 'B', 'A', 'D']);
    expect(vm.cancelled.map((s) => s.name), ['E']);
    vm.dispose();
  });

  test('veritabanı sürüm 1\'den 2\'ye geçer, kayıtlar korunur', () async {
    final factory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('subtrack');
    final path = '${dir.path}/v1.db';
    final old = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE subscriptions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL, amount_minor INTEGER NOT NULL,
              currency TEXT NOT NULL, cycle_unit TEXT NOT NULL,
              cycle_count INTEGER NOT NULL, start_date TEXT NOT NULL,
              category TEXT NOT NULL, color INTEGER NOT NULL,
              remind_days INTEGER, note TEXT NOT NULL DEFAULT ''
            )
          ''');
          await db.insert('subscriptions', {
            'name': 'Netflix',
            'amount_minor': 999,
            'currency': 'EUR',
            'cycle_unit': 'month',
            'cycle_count': 1,
            'start_date': '2026-01-05',
            'category': 'streaming',
            'color': 0,
          });
        },
      ),
    );
    await old.close();
    final service = DatabaseService(factory: factory, path: path);
    await service.open();
    final rows = await service.db.query('subscriptions');
    final s = Subscription.fromMap(rows.single);
    expect(s.name, 'Netflix');
    expect(s.isActive, isTrue);
    await service.close();
    await dir.delete(recursive: true);
  });
}
