import 'package:cekim/domain/demo_plan.dart';
import 'package:cekim/domain/heat_field.dart';
import 'package:cekim/domain/models/plan.dart';
import 'package:cekim/domain/signal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026);
  Plan plan(List<Sample> samples, {bool router = true}) => Plan(
    id: 1,
    name: 'Test',
    width: 10,
    height: 4,
    routerX: router ? 1 : null,
    routerY: router ? 2 : null,
    rooms: const [
      Room(name: 'Salon', x: 0, y: 0, w: 5, h: 4),
      Room(name: 'Oda', x: 5, y: 0, w: 5, h: 4),
    ],
    samples: samples,
  );

  test('ölçüm yoksa alan boş, kapsama sıfır', () {
    final f = HeatField(plan(const []));
    expect(f.isEmpty, isTrue);
    expect(f.coverage, 0);
    expect(f.advice().title, 'Ölçüm yok');
  });

  test('ölçüm noktasında tahmin ölçümün kendisi', () {
    final f = HeatField(plan([Sample(x: 2, y: 2, rssi: -50, createdAt: now)]));
    expect(f.estimate(2, 2), -50);
  });

  test('her yer iyiyse kapsama tam ve güçlendirici gerekmez', () {
    final f = HeatField(plan([
      Sample(x: 2, y: 2, rssi: -50, createdAt: now),
      Sample(x: 8, y: 2, rssi: -60, createdAt: now),
    ]));
    expect(f.coverage, 1);
    expect(f.advice().title, 'Güçlendiriciye gerek yok');
  });

  test('zayıf oda bulunur ve güçlendirici yeri önerilir', () {
    final f = HeatField(plan([
      Sample(x: 1, y: 2, rssi: -45, createdAt: now),
      Sample(x: 4, y: 2, rssi: -60, createdAt: now),
      Sample(x: 9, y: 2, rssi: -85, createdAt: now),
    ]));
    expect(f.weakest!.$1.name, 'Oda');
    expect(f.coverage, inExclusiveRange(0.2, 0.8));
    final a = f.advice();
    expect(a.hasSpot, isTrue);
    expect(a.x, inExclusiveRange(1, 9));
  });

  test('modem yoksa yer önerilmez', () {
    final f = HeatField(plan([Sample(x: 9, y: 2, rssi: -85, createdAt: now)], router: false));
    expect(f.advice().hasSpot, isFalse);
  });

  test('örnek evde yatak odası en zayıf', () {
    final f = HeatField(demoPlan());
    expect(f.weakest!.$1.name, 'Yatak odası');
    expect(SignalLevel.of(f.weakest!.$2), SignalLevel.poor);
  });

  test('seviye eşikleri', () {
    expect(SignalLevel.of(-50), SignalLevel.excellent);
    expect(SignalLevel.of(-67), SignalLevel.good);
    expect(SignalLevel.of(-70), SignalLevel.weak);
    expect(SignalLevel.of(-80), SignalLevel.poor);
    expect(band(5180), '5 GHz');
    expect(band(2437), '2,4 GHz');
  });
}
