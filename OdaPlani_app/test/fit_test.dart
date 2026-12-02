import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/domain/fit.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/models/furniture.dart';

Furniture item(int id, FurnitureKind k, double x, double y, {int turns = 0}) =>
    Furniture(
      id: id,
      roomId: 1,
      kind: k,
      name: k.label,
      width: k.width,
      depth: k.depth,
      x: x,
      y: y,
      quarterTurns: turns,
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
    final bed = item(1, FurnitureKind.doubleBed, 2, 1.5, turns: 1);
    expect(bed.spanX, 2.0);
    expect(bed.spanY, 1.6);
  });

  test('duvara değen mobilya geçerli, taşan geçersiz', () {
    final ok = item(1, FurnitureKind.wardrobe, 0.9, 0.3);
    final out = item(2, FurnitureKind.wardrobe, 0.5, 0.3);
    expect(invalidFurniture(rect, [ok]), isEmpty);
    expect(invalidFurniture(rect, [out]), {2});
  });

  test('içbükey köşeye giren mobilya geçersiz', () {
    final sofa = item(1, FurnitureKind.sofa, 3.2, 1.8);
    expect(boxInsideRoom(lShape, sofa.rect), isFalse);
    expect(
      boxInsideRoom(lShape, item(2, FurnitureKind.sofa, 1.5, 1).rect),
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
