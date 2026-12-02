import 'package:latlong2/latlong.dart';

/// Haritaya iğnelenmiş fotoğraf. [tripId] null ise geziden bağımsız.
class Photo {
  const Photo({
    required this.id,
    required this.path,
    required this.lat,
    required this.lng,
    required this.takenAt,
    this.tripId,
    this.labels = const [],
  });

  final int id;
  final int? tripId;
  final String path;
  final double lat;
  final double lng;
  final DateTime takenAt;

  /// Cihaz üstü ML Kit etiketleri (Türkçe), güvene göre sıralı.
  final List<String> labels;

  LatLng get latLng => LatLng(lat, lng);

  static const _sep = '|';

  Map<String, Object?> toRow() => {
    'trip_id': tripId,
    'path': path,
    'lat': lat,
    'lng': lng,
    'taken_at': takenAt.millisecondsSinceEpoch,
    'labels': labels.join(_sep),
  };

  factory Photo.fromRow(Map<String, Object?> r) {
    final labels = (r['labels'] as String?) ?? '';
    return Photo(
      id: r['id'] as int,
      tripId: r['trip_id'] as int?,
      path: r['path'] as String,
      lat: (r['lat'] as num).toDouble(),
      lng: (r['lng'] as num).toDouble(),
      takenAt: DateTime.fromMillisecondsSinceEpoch(r['taken_at'] as int),
      labels: labels.isEmpty ? const [] : labels.split(_sep),
    );
  }
}

/// Birbirine çok yakın (~20 m) fotoğrafları tek iğnede toplar.
/// Her grup çekim sırasına göredir; iğnede sonuncusu görünür.
List<List<Photo>> groupNearby(List<Photo> photos, {double cellDeg = 0.0002}) {
  final groups = <String, List<Photo>>{};
  for (final p in photos) {
    final key = '${(p.lat / cellDeg).round()}:${(p.lng / cellDeg).round()}';
    (groups[key] ??= []).add(p);
  }
  return groups.values.toList();
}
