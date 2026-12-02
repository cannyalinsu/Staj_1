import 'package:latlong2/latlong.dart';

/// Haritaya iğnelenmiş saha notu (sesle ya da yazarak). [tripId] null ise
/// geziden bağımsız.
class FieldNote {
  const FieldNote({
    required this.id,
    required this.text,
    required this.lat,
    required this.lng,
    required this.createdAt,
    this.tripId,
  });

  final int id;
  final int? tripId;
  final String text;
  final double lat;
  final double lng;
  final DateTime createdAt;

  LatLng get latLng => LatLng(lat, lng);

  Map<String, Object?> toRow() => {
    'trip_id': tripId,
    'text': text,
    'lat': lat,
    'lng': lng,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory FieldNote.fromRow(Map<String, Object?> r) => FieldNote(
    id: r['id'] as int,
    tripId: r['trip_id'] as int?,
    text: r['text'] as String,
    lat: (r['lat'] as num).toDouble(),
    lng: (r['lng'] as num).toDouble(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
  );
}
