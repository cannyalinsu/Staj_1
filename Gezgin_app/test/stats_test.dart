import 'package:flutter_test/flutter_test.dart';
import 'package:gezgin/domain/models/track_point.dart';
import 'package:gezgin/domain/models/trip.dart';
import 'package:gezgin/domain/stats.dart';

void main() {
  // 2 Aralık 2026 çarşamba.
  final now = DateTime(2026, 12, 2, 15);
  Trip trip(DateTime at, double m) =>
      Trip(id: 0, title: '', startedAt: at, distanceM: m);

  test('haftalık: pazartesi başlar, eskiden yeniye, boş haftalar 0', () {
    final b = weeklyBuckets(
      [
        trip(DateTime(2026, 11, 30, 9), 1000), // bu hafta (pazartesi)
        trip(DateTime(2026, 12, 2, 8), 500), // bu hafta
        trip(DateTime(2026, 11, 29, 23), 700), // geçen hafta (pazar)
      ],
      now,
      count: 3,
    );
    expect(b.map((e) => e.start), [
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 23),
      DateTime(2026, 11, 30),
    ]);
    expect(b.map((e) => e.distanceM), [0, 700, 1500]);
    expect(b.last.trips, 2);
  });

  test('aylık: yıl dönümünü doğru sayar', () {
    final b = monthlyBuckets(
      [
        trip(DateTime(2026, 7, 31), 300), // aralık dışında
        trip(DateTime(2026, 8, 1), 200),
        trip(DateTime(2026, 12, 1), 900),
      ],
      now,
      count: 5,
    );
    expect(b.first.start, DateTime(2026, 8));
    expect(b.map((e) => e.distanceM), [200, 0, 0, 0, 900]);
  });

  TrackPoint p(double lat, double? alt) =>
      TrackPoint(lat: lat, lng: 29, time: DateTime(2026), altitude: alt);

  test('tırmanış küçük titremeleri saymaz', () {
    final pts = [
      p(41, 100),
      p(41, 101),
      p(41, 99),
      p(41, 105),
      p(41, 104),
      p(41, 110),
    ];
    // Referans 100; 101 ve 99 eşik (3 m) altında kalır, sayılmaz.
    // 100→105 = +5; 104 eşik altı; 105→110 = +5.
    expect(elevationGain(pts), 10);
  });

  test('profil: mesafe birikir, düz rotada boş', () {
    final prof = elevationProfile([
      p(41.000, 10),
      p(41.001, 20),
      p(41.002, 15),
    ]);
    expect(prof.length, 3);
    expect(prof[1].distanceM, closeTo(111, 1));
    expect(prof[2].altitudeM, 15);
    expect(elevationProfile([p(41, 10), p(41.001, 10.4)]), isEmpty);
    expect(elevationProfile([p(41, null), p(41.001, null)]), isEmpty);
  });

  test('profil uzun rotada inceltilir, son nokta korunur', () {
    final pts = [
      for (var i = 0; i < 1000; i++) p(41 + i * 0.0001, i.toDouble()),
    ];
    final prof = elevationProfile(pts, maxPoints: 100);
    expect(prof.length, 101);
    expect(prof.last.altitudeM, 999);
  });
}
