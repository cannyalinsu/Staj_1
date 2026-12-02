import 'package:latlong2/latlong.dart';

import 'models/track_point.dart';

/// GPS gürültüsünü ayıklar ve mesafeyi biriktirir.
///
/// Reddedilen noktalar: doğruluğu kötü olanlar, bir öncekine çok yakın
/// olanlar (yerinde titreme) ve fiziksel olarak imkânsız sıçramalar.
class TrackFilter {
  TrackFilter({
    this.maxAccuracyM = 30,
    this.minStepM = 3,
    this.maxSpeedMs = 70,
  });

  final double maxAccuracyM;
  final double minStepM;
  final double maxSpeedMs;

  static const _distance = Distance();

  TrackPoint? _last;
  double totalM = 0;

  TrackPoint? get last => _last;

  /// Nokta kabul edilirse eklenen mesafeyi (m), edilmezse null döner.
  double? accept(TrackPoint p) {
    if ((p.accuracy ?? 0) > maxAccuracyM) return null;
    final last = _last;
    if (last == null) {
      _last = p;
      return 0;
    }
    final step = _distance.as(LengthUnit.Meter, last.latLng, p.latLng);
    if (step < minStepM) return null;
    final seconds = p.time.difference(last.time).inMilliseconds / 1000;
    if (seconds > 0 && step / seconds > maxSpeedMs) return null;
    _last = p;
    totalM += step;
    return step;
  }

  /// Kayıtlı noktalardan toplam mesafe (filtresiz).
  static double lengthOf(List<TrackPoint> points) {
    var sum = 0.0;
    for (var i = 1; i < points.length; i++) {
      sum += _distance.as(
        LengthUnit.Meter,
        points[i - 1].latLng,
        points[i].latLng,
      );
    }
    return sum;
  }
}
