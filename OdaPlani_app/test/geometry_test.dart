import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/models/room.dart';

void main() {
  const rect = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 3), Vec2(0, 3)];

  test('dikdörtgen alan ve çevre', () {
    expect(polygonArea(rect), 12);
    expect(polygonPerimeter(rect), 14);
  });

  test('köşe sırası ters olsa da alan aynı', () {
    expect(polygonArea(rect.reversed.toList()), 12);
  });

  test('L biçimli oda', () {
    const l = [
      Vec2(0, 0),
      Vec2(5, 0),
      Vec2(5, 2),
      Vec2(2, 2),
      Vec2(2, 4),
      Vec2(0, 4),
    ];
    expect(polygonArea(l), 14);
  });

  test('üçten az köşe alan vermez', () {
    expect(polygonArea(const [Vec2(0, 0), Vec2(1, 1)]), 0);
  });

  test('çokgen JSON gidiş-dönüş', () {
    expect(Room.decodePolygon(Room.encodePolygon(rect)), rect);
    expect(Room.decodePolygon(null), isEmpty);
  });
}
