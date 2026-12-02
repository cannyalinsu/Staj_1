import 'package:latlong2/latlong.dart';

import 'models/track_point.dart';
import 'models/trip.dart';

/// Grafikteki tek çubuk: bir hafta ya da ay.
class Bucket {
  const Bucket(this.start, this.distanceM, this.trips);

  final DateTime start;
  final double distanceM;
  final int trips;
}

/// Son [count] haftanın (pazartesi başlangıçlı) toplam mesafesi, eskiden yeniye.
List<Bucket> weeklyBuckets(List<Trip> trips, DateTime now, {int count = 8}) {
  final today = DateTime(now.year, now.month, now.day);
  final thisMonday = today.subtract(Duration(days: today.weekday - 1));
  final starts = [
    for (var i = count - 1; i >= 0; i--)
      DateTime(thisMonday.year, thisMonday.month, thisMonday.day - 7 * i),
  ];
  return _fill(trips, starts, (s) => DateTime(s.year, s.month, s.day + 7));
}

/// Son [count] ayın toplam mesafesi, eskiden yeniye.
List<Bucket> monthlyBuckets(List<Trip> trips, DateTime now, {int count = 6}) {
  final starts = [
    for (var i = count - 1; i >= 0; i--) DateTime(now.year, now.month - i),
  ];
  return _fill(trips, starts, (s) => DateTime(s.year, s.month + 1));
}

List<Bucket> _fill(
  List<Trip> trips,
  List<DateTime> starts,
  DateTime Function(DateTime) next,
) {
  return [
    for (final s in starts)
      () {
        final inside = trips.where(
          (t) => !t.startedAt.isBefore(s) && t.startedAt.isBefore(next(s)),
        );
        return Bucket(
          s,
          inside.fold(0.0, (sum, t) => sum + t.distanceM),
          inside.length,
        );
      }(),
  ];
}

/// Yükseklik profilinin bir noktası: yoldaki mesafe ve rakım (m).
class ElevationPoint {
  const ElevationPoint(this.distanceM, this.altitudeM);

  final double distanceM;
  final double altitudeM;
}

const _distance = Distance();

/// Mesafeye göre rakım; grafik için en fazla [maxPoints] noktaya inceltilir.
/// Rakım verisi yoksa ya da tamamen düzse boş liste.
List<ElevationPoint> elevationProfile(
  List<TrackPoint> points, {
  int maxPoints = 150,
}) {
  final out = <ElevationPoint>[];
  var d = 0.0;
  for (var i = 0; i < points.length; i++) {
    if (i > 0) {
      d += _distance.as(
        LengthUnit.Meter,
        points[i - 1].latLng,
        points[i].latLng,
      );
    }
    final alt = points[i].altitude;
    if (alt != null) out.add(ElevationPoint(d, alt));
  }
  if (out.length < 2) return const [];
  final alts = out.map((e) => e.altitudeM);
  final range =
      alts.reduce((a, b) => a > b ? a : b) -
      alts.reduce((a, b) => a < b ? a : b);
  if (range < 1) return const [];
  if (out.length <= maxPoints) return out;
  final step = out.length / maxPoints;
  return [
    for (var i = 0; i < maxPoints; i++) out[(i * step).floor()],
    out.last,
  ];
}

/// Toplam tırmanış (m). GPS rakımı titrek olduğundan [threshold] metreden
/// küçük iniş-çıkışlar sayılmaz (histerezis).
double elevationGain(List<TrackPoint> points, {double threshold = 3}) {
  double? ref;
  var gain = 0.0;
  for (final p in points) {
    final alt = p.altitude;
    if (alt == null) continue;
    if (ref == null) {
      ref = alt;
    } else if (alt - ref >= threshold) {
      gain += alt - ref;
      ref = alt;
    } else if (ref - alt >= threshold) {
      ref = alt;
    }
  }
  return gain;
}
