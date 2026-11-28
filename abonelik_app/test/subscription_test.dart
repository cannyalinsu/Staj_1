import 'package:flutter_test/flutter_test.dart';
import 'package:subtrack/domain/models/subscription.dart';

import 'testing/fakes.dart';

void main() {
  group('nextPayment', () {
    test('aylık: aynı gün ya da sonraki ay', () {
      final s = sub(start: DateTime(2026, 1, 15));
      expect(s.nextPayment(DateTime(2026, 3, 15)), DateTime(2026, 3, 15));
      expect(s.nextPayment(DateTime(2026, 3, 16)), DateTime(2026, 4, 15));
      expect(s.nextPayment(DateTime(2025, 6, 1)), DateTime(2026, 1, 15));
    });

    test('ayın 31. günü kısa aylarda son güne kırpılır', () {
      final s = sub(start: DateTime(2026, 1, 31));
      expect(s.nextPayment(DateTime(2026, 2, 1)), DateTime(2026, 2, 28));
      expect(s.nextPayment(DateTime(2026, 3, 1)), DateTime(2026, 3, 31));
      expect(s.nextPayment(DateTime(2028, 2, 1)), DateTime(2028, 2, 29));
    });

    test('haftalık, 3 aylık ve yıllık', () {
      final weekly = sub(start: DateTime(2026, 11, 2), unit: CycleUnit.week);
      expect(
        weekly.nextPayment(DateTime(2026, 11, 28)),
        DateTime(2026, 11, 30),
      );

      final quarterly = sub(start: DateTime(2026, 1, 10), count: 3);
      expect(
        quarterly.nextPayment(DateTime(2026, 5, 1)),
        DateTime(2026, 7, 10),
      );

      final yearly = sub(start: DateTime(2024, 2, 29), unit: CycleUnit.year);
      expect(yearly.nextPayment(DateTime(2025, 1, 1)), DateTime(2025, 2, 28));
      expect(yearly.nextPayment(DateTime(2028, 1, 1)), DateTime(2028, 2, 29));
    });
  });

  test('paymentsBetween: haftalık abonelik bir ayda 5 kez ödenebilir', () {
    final s = sub(start: DateTime(2026, 11, 2), unit: CycleUnit.week);
    final days = s.paymentsBetween(
      DateTime(2026, 11, 1),
      DateTime(2026, 12, 1),
    );
    expect(days.map((d) => d.day), [2, 9, 16, 23, 30]);
  });

  test('aylık ve yıllık maliyet', () {
    expect(
      sub(
        start: DateTime(2026),
        amount: 12000,
        unit: CycleUnit.year,
      ).monthlyCostMinor,
      1000,
    );
    expect(
      sub(start: DateTime(2026), amount: 3000, count: 3).monthlyCostMinor,
      1000,
    );
    expect(sub(start: DateTime(2026), amount: 999).yearlyCostMinor, 11988);
  });

  test('veritabanı satırına çevrilip geri okunur', () {
    final s = sub(
      id: 3,
      start: DateTime(2026, 4, 9),
    ).copyWith(remindDaysBefore: () => 3, note: 'aile planı');
    final back = Subscription.fromMap(s.toMap());
    expect(back.toMap(), s.toMap());
  });
}
