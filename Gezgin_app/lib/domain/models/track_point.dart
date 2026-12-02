import 'package:latlong2/latlong.dart';

/// Rotadaki tek GPS noktası.
class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lng,
    required this.time,
    this.altitude,
    this.accuracy,
  });

  final double lat;
  final double lng;
  final DateTime time;
  final double? altitude;
  final double? accuracy;

  LatLng get latLng => LatLng(lat, lng);

  Map<String, Object?> toRow(int tripId) => {
    'trip_id': tripId,
    'lat': lat,
    'lng': lng,
    'alt': altitude,
    'accuracy': accuracy,
    'time': time.millisecondsSinceEpoch,
  };

  factory TrackPoint.fromRow(Map<String, Object?> r) => TrackPoint(
    lat: (r['lat'] as num).toDouble(),
    lng: (r['lng'] as num).toDouble(),
    time: DateTime.fromMillisecondsSinceEpoch(r['time'] as int),
    altitude: (r['alt'] as num?)?.toDouble(),
    accuracy: (r['accuracy'] as num?)?.toDouble(),
  );
}
