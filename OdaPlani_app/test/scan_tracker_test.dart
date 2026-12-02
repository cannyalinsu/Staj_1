import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/models/ar_frame.dart';
import 'package:oda_plani/domain/models/furniture.dart';
import 'package:oda_plani/domain/scan_tracker.dart';

Sighting see(String label, double x, double z, double width, {double? h}) =>
    Sighting(
      label: label,
      score: 0.8,
      front: Vec2(x, z),
      dir: const Vec2(0, -1), // kamera +z'de, eşyaya -z yönünde bakıyor
      width: width,
      height: h,
    );

void main() {
  test('aynı eşya birleşir, ikinci görüşte onaylanır', () {
    final t = ScanTracker()..add(see('couch', 1, -2, 2.0, h: 0.8));
    expect(t.objects.single.confirmed, isFalse);
    t.add(see('couch', 1.1, -2.05, 2.2, h: 0.9));
    final o = t.objects.single;
    expect(o.confirmed, isTrue);
    expect(o.kind, FurnitureKind.sofa);
    expect(o.width, closeTo(2.1, 1e-9));
    expect(o.height, closeTo(0.85, 1e-9));
    // Merkez, ön kenardan bakış yönünde yarım derinlik içeride.
    expect(o.center.y, closeTo(-2.025 - 0.45, 1e-9));
  });

  test('uzak ya da farklı türler ayrı eşya olur, ilgisizler atılır', () {
    final t = ScanTracker()
      ..add(see('chair', 0, -1, 0.5))
      ..add(see('chair', 2, -1, 0.5))
      ..add(see('tv', 0, -1, 1.0))
      ..add(see('person', 0, -1, 0.5));
    expect(t.objects.length, 3);
  });

  test('genişliğe göre tek/çift yatak, koltuk/kanepe', () {
    expect(kindForLabel('bed', 1.0), FurnitureKind.singleBed);
    expect(kindForLabel('bed', 1.6), FurnitureKind.doubleBed);
    expect(kindForLabel('couch', 0.9), FurnitureKind.armchair);
  });

  test('plan koordinatına taşıma, oda dışını atma, duvara hizalama', () {
    final t = ScanTracker();
    for (var i = 0; i < 2; i++) {
      t
        ..add(see('bed', 3, 4, 1.6)) // odanın içinde
        ..add(see('chair', 30, 30, 0.5)); // dışında
    }
    const room = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 5), Vec2(0, 5)];
    final placed = objectsInRoom(t.objects, room, const Vec2(1, 1));
    expect(placed.single.kind, FurnitureKind.doubleBed);
    expect(placed.single.center.x, closeTo(2, 1e-9));
    expect(alignToWall(0.2, 0), closeTo(0, 1e-9));
    expect(alignToWall(math.pi / 2 - 0.1, 0), closeTo(math.pi / 2, 1e-9));
  });

  test('ArFrame izdüşümü: birim matris', () {
    final f = ArFrame(
      tracking: true,
      viewProj: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
      viewport: const Size(200, 400),
      pixelRatio: 2,
    );
    expect(f.project(0, 0, 0), const Offset(50, 100));
    expect(f.project(1, 1, 0), const Offset(100, 0));
  });
}
