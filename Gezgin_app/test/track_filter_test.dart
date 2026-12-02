import 'package:flutter_test/flutter_test.dart';
import 'package:gezgin/domain/models/track_point.dart';
import 'package:gezgin/domain/track_filter.dart';

void main() {
  final t0 = DateTime(2026, 12, 2, 10);
  TrackPoint at(double lat, double lng, int sec, {double acc = 5}) =>
      TrackPoint(
        lat: lat,
        lng: lng,
        time: t0.add(Duration(seconds: sec)),
        accuracy: acc,
      );

  test('ilk nokta kabul edilir, mesafe 0', () {
    final f = TrackFilter();
    expect(f.accept(at(41, 29, 0)), 0);
    expect(f.totalM, 0);
  });

  test('~111 m kuzey adımı biriktirilir', () {
    final f = TrackFilter()..accept(at(41, 29, 0));
    final step = f.accept(at(41.001, 29, 60))!;
    expect(step, closeTo(111, 1));
    expect(f.totalM, closeTo(111, 1));
  });

  test('doğruluğu kötü nokta reddedilir', () {
    final f = TrackFilter()..accept(at(41, 29, 0));
    expect(f.accept(at(41.001, 29, 60, acc: 80)), isNull);
  });

  test('yerinde titreme (<3 m) reddedilir', () {
    final f = TrackFilter()..accept(at(41, 29, 0));
    expect(f.accept(at(41.00001, 29, 5)), isNull);
  });

  test('imkânsız sıçrama reddedilir, sonraki gerçek nokta kabul', () {
    final f = TrackFilter()..accept(at(41, 29, 0));
    expect(f.accept(at(41.1, 29, 2)), isNull); // 11 km / 2 sn
    expect(f.accept(at(41.0005, 29, 30)), isNotNull);
  });

  test('lengthOf toplam uzunluk', () {
    final pts = [at(41, 29, 0), at(41.001, 29, 60), at(41.002, 29, 120)];
    expect(TrackFilter.lengthOf(pts), closeTo(222, 2));
  });
}
