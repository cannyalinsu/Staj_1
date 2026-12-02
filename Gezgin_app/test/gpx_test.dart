import 'package:flutter_test/flutter_test.dart';
import 'package:gezgin/domain/gpx.dart';
import 'package:gezgin/domain/models/field_note.dart';
import 'package:gezgin/domain/models/photo.dart';
import 'package:gezgin/domain/models/track_point.dart';
import 'package:gezgin/domain/models/trip.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 2, 7, 47);
  final trip = Trip(id: 1, title: 'Köprü & sahil <akşam>', startedAt: t0);
  final points = [
    TrackPoint(lat: 41.0451, lng: 29.0301, time: t0, altitude: 20),
    TrackPoint(
      lat: 41.0453,
      lng: 29.0302,
      time: t0.add(const Duration(seconds: 5)),
    ),
  ];

  test('rota, rakım ve UTC zaman yazılır', () {
    final gpx = buildGpx(trip, points);
    expect(gpx, contains('<gpx version="1.1" creator="Gezgin"'));
    expect(
      gpx,
      contains(
        '<trkpt lat="41.0451000" lon="29.0301000"><ele>20.0</ele>'
        '<time>2026-12-02T07:47:00Z</time></trkpt>',
      ),
    );
    // Rakımsız nokta: <ele> yok.
    expect(gpx, contains('lon="29.0302000"><time>2026-12-02T07:47:05Z</time>'));
  });

  test('başlık XML için kaçışlanır', () {
    expect(
      buildGpx(trip, points),
      contains('<name>Köprü &amp; sahil &lt;akşam&gt;</name>'),
    );
  });

  test('not ve fotoğraf iğne (wpt) olur', () {
    final gpx = buildGpx(
      trip,
      points,
      notes: [
        FieldNote(id: 1, text: 'Kahve molası', lat: 41, lng: 29, createdAt: t0),
      ],
      photos: [
        Photo(
          id: 1,
          path: 'x',
          lat: 41,
          lng: 29,
          takenAt: t0,
          labels: const ['deniz', 'köprü'],
        ),
      ],
    );
    expect('<wpt '.allMatches(gpx).length, 2);
    expect(gpx, contains('<name>Kahve molası</name>'));
    expect(gpx, contains('<name>deniz, köprü</name>'));
  });

  test('dosya adı ASCII ve güvenli', () {
    expect(gpxFileName('Gezi · 2 Aralık, 07:47'), 'Gezi_2_Aralik_07_47.gpx');
    expect(gpxFileName('Şişli Çarşı'), 'Sisli_Carsi.gpx');
    expect(gpxFileName('···'), 'gezi.gpx');
  });
}
