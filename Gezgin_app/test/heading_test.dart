import 'package:flutter_test/flutter_test.dart';
import 'package:gezgin/domain/heading.dart';

void main() {
  // Telefon masada düz yatıyor (yerçekimi +z). Manyetik alan kuzeye ve
  // aşağı bakar (Türkiye'de ~25 µT yatay, ~-40 µT dikey).
  double? flat(double mx, double my) =>
      headingFrom(ax: 0, ay: 0, az: 9.81, mx: mx, my: my, mz: -40);

  test('telefonun üstü kuzeyi gösteriyor → 0°', () {
    expect(flat(0, 25), closeTo(0, 0.01));
  });

  test('üstü doğuyu gösteriyor → 90°', () {
    // Kuzey telefonun solunda (-x).
    expect(flat(-25, 0), closeTo(90, 0.01));
  });

  test('üstü batıyı gösteriyor → 270°', () {
    expect(flat(25, 0), closeTo(270, 0.01));
  });

  test('üstü güneyi gösteriyor → 180°', () {
    expect(flat(0, -25), closeTo(180, 0.01));
  });

  test('telefon dik tutulunca da (yerçekimi +y) kuzey 0°', () {
    // Ekran bize dönük, üst kenar yukarıda; kuzey ekranın arkasında (-z).
    final h = headingFrom(ax: 0, ay: 9.81, az: 0, mx: 0, my: -40, mz: -25);
    expect(h, closeTo(0, 0.01));
  });

  test('manyetik alan yoksa null', () {
    expect(headingFrom(ax: 0, ay: 0, az: 9.81, mx: 0, my: 0, mz: 0), isNull);
  });

  test('yumuşatma 359°→1° geçişinde kısa yoldan gider', () {
    final s = smoothAngle(359, 1, factor: 0.5);
    expect(s, closeTo(0, 0.01));
  });

  test('8 yön etiketi', () {
    expect(compassLabel(0), 'K');
    expect(compassLabel(350), 'K');
    expect(compassLabel(44), 'KD');
    expect(compassLabel(90), 'D');
    expect(compassLabel(225), 'GB');
    expect(compassLabel(300), 'KB');
  });
}
