import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:subtrack/data/repositories/subscription_repository_local.dart';
import 'package:subtrack/data/services/database_service.dart';
import 'package:subtrack/domain/models/price_history.dart';
import 'package:subtrack/domain/models/usage_check.dart';

import 'testing/fakes.dart';

void main() {
  final today = DateTime(2026, 11, 28);

  setUpAll(sqfliteFfiInit);

  group('zam radarı', () {
    AmountEntry e(DateTime d, int a) => AmountEntry(date: d, amountMinor: a);

    test('12 ay önceki tutara göre yüzde ve yıllık etki', () {
      final s = sub(amount: 9999, start: DateTime(2024, 3, 1));
      final trend = PriceTrend.of(s, [
        e(DateTime(2024, 3, 1), 5999),
        e(DateTime(2025, 6, 1), 7999),
        e(DateTime(2026, 9, 1), 9999),
      ], today)!;
      // 28 Kas 2025'te geçerli olan 79,99.
      expect(trend.baseline, 7999);
      expect(trend.since, DateTime(2025, 6, 1));
      expect(trend.percent, closeTo(25, 0.1));
      expect(trend.extraPerYear, closeTo(2000 * 12, 1));
    });

    test('değişiklik yoksa, faturalarda ve taksitlerde radar yok', () {
      final s = sub(amount: 1000, start: DateTime(2026));
      expect(PriceTrend.of(s, [e(DateTime(2026), 1000)], today), isNull);
      final bill = s.copyWith(isVariable: true);
      expect(
        PriceTrend.of(bill, [
          e(DateTime(2026), 800),
          e(DateTime(2026, 10), 1000),
        ], today),
        isNull,
      );
    });

    test('normalize: aynı gün sonuncusu kalır, tekrarlar atılır', () {
      final list = AmountEntry.normalize([
        e(DateTime(2026, 1, 1), 100),
        e(DateTime(2026, 1, 1), 120),
        e(DateTime(2026, 3, 1), 120),
        e(DateTime(2026, 5, 1), 150),
      ]);
      expect(list.map((x) => x.amountMinor), [120, 150]);
    });
  });

  group('taksit', () {
    final phone = sub(
      amount: 250000,
      start: DateTime(2026, 8, 8),
    ).copyWith(installments: () => 6);

    test('taksitler bitince ödeme yok', () {
      expect(phone.paidInstallments(today), 4); // Ağu, Eyl, Eki, Kas
      expect(phone.paymentsBetween(today, DateTime(2028)).map((d) => d.month), [
        12,
        1,
      ]);
      expect(phone.hasEnded(today), isFalse);
      expect(phone.hasEnded(DateTime(2027, 1, 9)), isTrue);
      expect(phone.costWithinYear(today), 2 * 250000);
    });

    test('taksit ve faturalar değer kontrolüne girmez', () {
      expect(needsUsageCheck(phone.copyWith(id: 1)), isFalse);
      expect(
        needsUsageCheck(
          sub(id: 2, start: DateTime(2026)).copyWith(isVariable: true),
        ),
        isFalse,
      );
    });
  });

  test(
    'veritabanı: tutar geçmişi eklemede, zamda ve faturada yazılır',
    () async {
      final dir = await Directory.systemTemp.createTemp('subtrack');
      final db = DatabaseService(
        factory: databaseFactoryFfi,
        path: '${dir.path}/h.db',
      );
      await db.open();
      final repo = SubscriptionRepositoryLocal(
        database: db,
        reminders: FakeReminderService(),
        clock: () => today,
      );

      final s = await repo.save(sub(amount: 5999, start: DateTime(2026, 1, 5)));
      await repo.save(s.copyWith(amountMinor: 7999));
      var history = await repo.amountHistory(s.id!);
      expect(history.map((e) => e.amountMinor), [5999, 7999]);
      expect(history.last.date, today);

      final bill = await repo.save(
        sub(amount: 80000, start: DateTime(2026)).copyWith(isVariable: true),
      );
      await repo.recordAmount(bill.id!, 95000, DateTime(2026, 11, 1));
      expect((await repo.getById(bill.id!))!.amountMinor, 95000);
      expect(
        (await repo.allAmountHistory()).keys,
        containsAll([s.id, bill.id]),
      );

      await repo.delete(s.id!);
      history = await repo.amountHistory(s.id!);
      expect(history, isEmpty);

      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
