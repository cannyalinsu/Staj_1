import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/models/ar_frame.dart';

void main() {
  test('izleme yoksa sebep okunur', () {
    final f = ArFrame.fromMap({
      'state': 'limited',
      'reason': 'INSUFFICIENT_LIGHT',
    }, 2);
    expect(f.tracking, isFalse);
    expect(f.failureReason, 'INSUFFICIENT_LIGHT');
  });

  test('köşeler ve ekran konumları ayrıştırılır', () {
    final f = ArFrame.fromMap({
      'state': 'tracking',
      'planeFound': true,
      'aim': [1.0, 2.0],
      'world': [0.0, 0.0, 3.0, 0.0],
      'screen': [100.0, 200.0, double.nan, double.nan],
      'planes': [
        [0.0, 0.0, 20.0, 0.0, 20.0, 20.0],
      ],
    }, 2);
    expect(f.aim, const Vec2(1, 2));
    expect(f.corners, const [Vec2(0, 0), Vec2(3, 0)]);
    expect(f.cornersOnScreen.first, const Offset(50, 100));
    expect(f.cornersOnScreen.last, isNull);
    expect(f.planes.single.length, 3);
  });

  test('normalized sol üstü sıfıra taşır', () {
    expect(normalized(const [Vec2(-1, 2), Vec2(3, 5)]), const [
      Vec2(0, 0),
      Vec2(4, 3),
    ]);
  });
}
