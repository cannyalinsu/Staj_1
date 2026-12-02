import 'package:flutter_test/flutter_test.dart';

import 'dart:math' as math;

import 'package:oda_plani/domain/fit.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/models/furniture.dart';

Furniture item(int id, FurnitureKind k, double x, double y, {double a = 0}) =>
    Furniture(
      id: id,
      roomId: 1,
      kind: k,
      name: k.label,
      width: k.width,
      depth: k.depth,
      height: k.height,
      x: x,
      y: y,
      angle: a,
    );

void main() {
  const rect = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 3), Vec2(0, 3)];
  // 5×4 L: sağ üst 2×2 köşe eksik
  const lShape = [
    Vec2(0, 0),
    Vec2(3, 0),
    Vec2(3, 2),
    Vec2(5, 2),
    Vec2(5, 4),
    Vec2(0, 4),
  ];

  test('dönünce kaplama yer değiştirir', () {
    final bed = item(1, FurnitureKind.doubleBed, 2, 1.5, a: math.pi / 2);
    final b = bounds(bed.corners);
    expect(b.maxX - b.minX, closeTo(2.0, 1e-9));
    expect(b.maxY - b.minY, closeTo(1.6, 1e-9));
  });

  test('eğik mobilya: köşesi duvardan taşar, çakışma doğru', () {
    // 45° dönmüş kanepe 2,12 m yer kaplar; 2 m koridora sığmaz.
    const narrow = [Vec2(0, 0), Vec2(2, 0), Vec2(2, 4), Vec2(0, 4)];
    final sofa = item(1, FurnitureKind.sofa, 1, 2, a: math.pi / 4);
    expect(invalidFurniture(narrow, [sofa]), {1});
    // Çapraz dizilmiş iki eğik koltuk: saran kutuları çakışsa da
    // kendileri çakışmaz.
    final a = item(1, FurnitureKind.armchair, 1, 1, a: math.pi / 4);
    final b = item(2, FurnitureKind.armchair, 1.65, 1.65, a: math.pi / 4);
    expect(invalidFurniture(rect, [a, b]), isEmpty);
    expect(snapAngle(-0.1), closeTo(0, 1e-9));
    expect(snapAngle(math.pi * 2 + 0.3), closeTo(math.pi / 12, 1e-9));
  });

  test('duvara değen mobilya geçerli, taşan geçersiz', () {
    final ok = item(1, FurnitureKind.wardrobe, 0.9, 0.3);
    final out = item(2, FurnitureKind.wardrobe, 0.5, 0.3);
    expect(invalidFurniture(rect, [ok]), isEmpty);
    expect(invalidFurniture(rect, [out]), {2});
  });

  test('içbükey köşeye giren mobilya geçersiz', () {
    final sofa = item(1, FurnitureKind.sofa, 3.2, 1.8);
    expect(quadInsideRoom(lShape, sofa.corners), isFalse);
    expect(
      quadInsideRoom(lShape, item(2, FurnitureKind.sofa, 1.5, 1).corners),
      isTrue,
    );
  });

  test('çakışma: halı hariç', () {
    final a = item(1, FurnitureKind.armchair, 1, 1);
    final b = item(2, FurnitureKind.armchair, 1.5, 1);
    final rug = item(3, FurnitureKind.rug, 2, 1.5);
    expect(invalidFurniture(rect, [a, b]), {1, 2});
    expect(invalidFurniture(rect, [a, rug]), isEmpty);
  });

  test('boş yer bulma ve sığmama', () {
    final bed = item(1, FurnitureKind.doubleBed, 2, 1.5);
    // Yatağın yanında 1,8 m'lik gardıroba yer yok, kitaplığa var.
    expect(findSpot(rect, [bed], 1.8, 0.6), isNull);
    final spot = findSpot(rect, [bed], 0.8, 0.3);
    expect(spot, isNotNull);
    final shelf = item(2, FurnitureKind.bookshelf, spot!.x, spot.y);
    expect(invalidFurniture(rect, [bed, shelf]), isEmpty);
    expect(findSpot(rect, const [], 5, 1), isNull);
  });

  test('dolu oran', () {
    final bed = item(1, FurnitureKind.doubleBed, 2, 1.5);
    expect(occupiedRatio(rect, [bed]), closeTo(3.2 / 12, 1e-9));
  });
}
