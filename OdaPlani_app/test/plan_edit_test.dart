import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/plan_edit.dart';

void main() {
  const rect = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 3), Vec2(0, 3)];

  test('köşe taşıma komşuya hizalanır ve ızgaraya oturur', () {
    final r = moveCorner(rect, 2, const Vec2(4.07, 3.42));
    expect(r[2].x, 4); // komşu (4, 0) ile aynı x
    expect(r[2].y, closeTo(3.4, 1e-9));
  });

  test('kenar ortasına köşe ekleme ve silme', () {
    final r = insertCorner(rect, 0);
    expect(r.length, 5);
    expect(r[1], const Vec2(2, 0));
    expect(removeCorner(r, 1), rect);
    expect(
      removeCorner(const [Vec2(0, 0), Vec2(1, 0), Vec2(0, 1)], 0).length,
      3,
    );
  });

  test('kenar uzunluğu değiştirme', () {
    final r = setEdgeLength(rect, 0, 5);
    expect(r[1], const Vec2(5, 0));
    expect(r[2], rect[2]);
  });

  test('dikleştirme hafif eğik dikdörtgeni düzeltir', () {
    const skew = [Vec2(0, 0), Vec2(4, 0.15), Vec2(3.9, 3.1), Vec2(-0.1, 2.95)];
    final r = squareUp(skew);
    expect(r[0].y, closeTo(r[1].y, 1e-9));
    expect(r[1].x, closeTo(r[2].x, 1e-9));
    expect(r[2].y, closeTo(r[3].y, 1e-9));
    expect(r[3].x, closeTo(r[0].x, 1e-9));
    expect(polygonArea(r), closeTo(12, 0.4));
  });

  test('içinde mi ve kendini kesme', () {
    expect(containsPoint(rect, const Vec2(1, 1)), isTrue);
    expect(containsPoint(rect, const Vec2(5, 1)), isFalse);
    expect(selfIntersects(rect), isFalse);
    expect(
      selfIntersects(const [Vec2(0, 0), Vec2(4, 3), Vec2(4, 0), Vec2(0, 3)]),
      isTrue,
    );
  });
}
