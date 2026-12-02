import 'models/field_note.dart';
import 'models/photo.dart';
import 'models/track_point.dart';
import 'models/trip.dart';

/// Geziyi GPX 1.1'e çevirir (Strava, Komoot, Google Earth vb. açar).
/// Rota `<trk>`, saha notları ve fotoğraflar `<wpt>` olur.
String buildGpx(
  Trip trip,
  List<TrackPoint> points, {
  List<FieldNote> notes = const [],
  List<Photo> photos = const [],
}) {
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<gpx version="1.1" creator="Gezgin" '
      'xmlns="http://www.topografix.com/GPX/1/1">',
    )
    ..writeln('  <metadata>')
    ..writeln('    <name>${_esc(trip.title)}</name>')
    ..writeln('    <time>${_time(trip.startedAt)}</time>')
    ..writeln('  </metadata>');

  for (final n in notes) {
    _wpt(b, n.lat, n.lng, n.createdAt, n.text, 'Saha notu');
  }
  for (final p in photos) {
    final name = p.labels.isEmpty ? 'Fotoğraf' : p.labels.join(', ');
    _wpt(b, p.lat, p.lng, p.takenAt, name, 'Fotoğraf');
  }

  b
    ..writeln('  <trk>')
    ..writeln('    <name>${_esc(trip.title)}</name>')
    ..writeln('    <trkseg>');
  for (final p in points) {
    b.write('      <trkpt lat="${_coord(p.lat)}" lon="${_coord(p.lng)}">');
    if (p.altitude != null) {
      b.write('<ele>${p.altitude!.toStringAsFixed(1)}</ele>');
    }
    b.writeln('<time>${_time(p.time)}</time></trkpt>');
  }
  b
    ..writeln('    </trkseg>')
    ..writeln('  </trk>')
    ..writeln('</gpx>');
  return b.toString();
}

void _wpt(
  StringBuffer b,
  double lat,
  double lng,
  DateTime at,
  String name,
  String type,
) {
  b
    ..writeln('  <wpt lat="${_coord(lat)}" lon="${_coord(lng)}">')
    ..writeln('    <time>${_time(at)}</time>')
    ..writeln('    <name>${_esc(name)}</name>')
    ..writeln('    <type>$type</type>')
    ..writeln('  </wpt>');
}

String _coord(double v) => v.toStringAsFixed(7);

/// GPX zamanı UTC ve ISO 8601 ister: 2026-12-02T07:47:00Z.
String _time(DateTime t) => '${t.toUtc().toIso8601String().split('.').first}Z';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Dosya adı: "Gezi · 2 Aralık" → "Gezi_2_Aralik.gpx" (paylaşılan
/// uygulamalar Türkçe/özel karakterde sorun çıkarmasın diye ASCII).
String gpxFileName(String title) {
  const tr = {
    'ç': 'c',
    'Ç': 'C',
    'ğ': 'g',
    'Ğ': 'G',
    'ı': 'i',
    'İ': 'I',
    'ö': 'o',
    'Ö': 'O',
    'ş': 's',
    'Ş': 'S',
    'ü': 'u',
    'Ü': 'U',
  };
  final ascii = title.split('').map((c) => tr[c] ?? c).join();
  final safe = ascii
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${safe.isEmpty ? 'gezi' : safe}.gpx';
}
