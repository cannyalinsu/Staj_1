import 'package:flutter_test/flutter_test.dart';
import 'package:gezgin/domain/label_tr.dart';
import 'package:gezgin/domain/models/photo.dart';

void main() {
  test('etiketler çevrilir, bilinmeyen ve tekrar atılır', () {
    expect(
      translateLabels(['Sky', 'Zzz', 'Cloud', 'Sky', 'Jungle', 'Forest']),
      ['gökyüzü', 'bulut', 'orman'],
    );
  });

  test('en fazla 5 etiket', () {
    expect(translateLabels(labelTr.keys).length, 5);
  });

  test('Photo satıra yazılıp geri okunur', () {
    final photo = Photo(
      id: 7,
      tripId: 3,
      path: '/x/1.jpg',
      lat: 41.0,
      lng: 29.0,
      takenAt: DateTime(2026, 12, 2, 10),
      labels: const ['deniz', 'gün batımı'],
    );
    final back = Photo.fromRow({...photo.toRow(), 'id': 7});
    expect(back.tripId, 3);
    expect(back.labels, ['deniz', 'gün batımı']);
    expect(back.takenAt, photo.takenAt);
  });

  test('yakın fotoğraflar tek grupta, uzaktaki ayrı', () {
    Photo at(int id, double lat, double lng) =>
        Photo(id: id, path: '$id', lat: lat, lng: lng, takenAt: DateTime(2026));
    final groups = groupNearby([
      at(1, 41.00600, 28.98000),
      at(2, 41.00601, 28.98001), // ~1.5 m öte
      at(3, 41.01000, 28.98000), // ~440 m öte
    ]);
    expect(groups.length, 2);
    expect(groups.first.map((p) => p.id), [1, 2]);
  });

  test('etiketsiz fotoğraf boş liste', () {
    final back = Photo.fromRow({
      'id': 1,
      'trip_id': null,
      'path': 'a',
      'lat': 1,
      'lng': 2,
      'taken_at': 0,
      'labels': '',
    });
    expect(back.labels, isEmpty);
    expect(back.tripId, isNull);
  });
}
