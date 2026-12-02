import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/domain/geometry.dart';
import 'package:oda_plani/domain/models/furniture.dart';
import 'package:oda_plani/domain/scene3d.dart';

Furniture box(
  int id,
  double x,
  double y, {
  FurnitureKind k = FurnitureKind.wardrobe,
  double a = 0,
}) => Furniture(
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
  const size = Size(400, 800);
  const room = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 3), Vec2(0, 3)];

  test('hedef ekranın ortasına düşer, ışın geri ona gider', () {
    final cam = OrbitCamera.fit(room, 2.6);
    final c = cam.project(cam.target, size)!;
    expect(c.dx, closeTo(200, 1e-6));
    expect(c.dy, closeTo(400, 1e-6));

    const p = Vec3(1, 0, 2);
    final s = cam.project(p, size)!;
    final hit = cam.ray(s, size).hitFloor()!;
    expect(hit.x, closeTo(1, 1e-6));
    expect(hit.z, closeTo(2, 1e-6));
  });

  test('yukarıdan bakınca plan yönü korunur (ayna yok)', () {
    final cam = OrbitCamera.fit(
      room,
      2.6,
    ).copyWith(pitch: OrbitCamera.maxPitch, yaw: 0);
    final a = cam.project(const Vec3(0, 0, 0), size)!;
    final b = cam.project(const Vec3(4, 0, 0), size)!;
    final c = cam.project(const Vec3(0, 0, 3), size)!;
    expect(b.dx, greaterThan(a.dx)); // plan x sağa
    expect(c.dy, greaterThan(a.dy)); // plan y aşağı
  });

  test('ışın en yakın mobilyayı seçer, halıyı en son', () {
    final cam = OrbitCamera.fit(room, 2.6);
    final w = box(1, 2, 1.5);
    final rug = box(2, 2, 1.5, k: FurnitureKind.rug);
    final s = cam.project(const Vec3(2, 1, 1.5), size)!;
    expect(pickFurniture(cam.ray(s, size), [rug, w])?.id, 1);
    final far = cam.project(const Vec3(3.9, 0, 2.9), size)!;
    expect(pickFurniture(cam.ray(far, size), [w]), isNull);
  });

  test('dönmüş kutuya çarpma', () {
    final f = box(1, 0, 0, a: math.pi / 2); // 1.8 en artık z yönünde
    const down = Vec3(0, -1, 0);
    expect(
      rayHitFurniture(const Ray(Vec3(0, 5, 0.8), down), f),
      closeTo(3, 1e-9),
    );
    expect(rayHitFurniture(const Ray(Vec3(0.8, 5, 0), down), f), isNull);
  });

  test('yakın düzlem kırpma', () {
    final out = OrbitCamera.clipNear(const [
      Vec3(0, 0, -1),
      Vec3(1, 0, 1),
      Vec3(-1, 0, 1),
    ]);
    expect(out.every((v) => v.z >= OrbitCamera.near - 1e-9), isTrue);
    expect(out.length, 4);
  });
}
