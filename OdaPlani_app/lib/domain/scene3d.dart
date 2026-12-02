import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'geometry.dart';
import 'models/furniture.dart';

/// 3B nokta/vektör. Dünya: X = plan x, Z = plan y, Y yukarı (m).
class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  static const up = Vec3(0, 1, 0);

  /// Plan noktasını [height] yüksekliğe taşır.
  factory Vec3.fromPlan(Vec2 p, [double height = 0]) => Vec3(p.x, height, p.y);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  Vec3 get normalized {
    final l = length;
    return l == 0 ? this : this * (1 / l);
  }

  Vec2 get plan => Vec2(x, z);

  @override
  String toString() => 'Vec3($x, $y, $z)';
}

class Ray {
  const Ray(this.origin, this.dir);
  final Vec3 origin;
  final Vec3 dir;

  Vec3 at(double t) => origin + dir * t;

  /// Yatay düzlemle (y = [height]) kesişim; yoksa null.
  Vec3? hitFloor([double height = 0]) {
    if (dir.y.abs() < 1e-9) return null;
    final t = (height - origin.y) / dir.y;
    return t > 0 ? at(t) : null;
  }
}

/// Bir hedefin etrafında dönen kamera (yaw: yatay, pitch: yukarıdan bakış).
class OrbitCamera {
  const OrbitCamera({
    required this.target,
    required this.yaw,
    required this.pitch,
    required this.distance,
    this.fov = 50 * math.pi / 180,
  });

  static const minPitch = 0.15, maxPitch = 1.5;
  static const minDistance = 0.8, maxDistance = 40.0;
  static const near = 0.05;

  final Vec3 target;
  final double yaw;
  final double pitch;
  final double distance;
  final double fov;

  /// Odanın tamamını gören eğik başlangıç görünümü.
  factory OrbitCamera.fit(List<Vec2> room, double ceiling) {
    final b = bounds(room);
    final w = b.maxX - b.minX, d = b.maxY - b.minY;
    // Odayı saran kürenin tamamı görüş açısına sığsın.
    final radius = math.sqrt(w * w + d * d + ceiling * ceiling) / 2;
    const fov = 50 * math.pi / 180;
    return OrbitCamera(
      target: Vec3((b.minX + b.maxX) / 2, 0.3, (b.minY + b.maxY) / 2),
      yaw: 0.5,
      pitch: 0.85,
      distance: (radius / math.sin(fov / 2)).clamp(minDistance, maxDistance),
      fov: fov,
    );
  }

  OrbitCamera copyWith({
    Vec3? target,
    double? yaw,
    double? pitch,
    double? distance,
  }) => OrbitCamera(
    target: target ?? this.target,
    yaw: yaw ?? this.yaw,
    pitch: (pitch ?? this.pitch).clamp(minPitch, maxPitch),
    distance: (distance ?? this.distance).clamp(minDistance, maxDistance),
    fov: fov,
  );

  Vec3 get eye =>
      target +
      Vec3(
            math.cos(pitch) * math.sin(yaw),
            math.sin(pitch),
            math.cos(pitch) * math.cos(yaw),
          ) *
          distance;

  Vec3 get forward => (target - eye).normalized;
  Vec3 get right => forward.cross(Vec3.up).normalized;
  Vec3 get upVec => right.cross(forward);

  double focal(Size s) => math.min(s.width, s.height) / 2 / math.tan(fov / 2);

  /// Kamera uzayı: (sağ, yukarı, ileri derinlik).
  Vec3 toView(Vec3 p) {
    final d = p - eye;
    return Vec3(d.dot(right), d.dot(upVec), d.dot(forward));
  }

  Offset viewToScreen(Vec3 v, Size s) {
    final f = focal(s);
    return Offset(s.width / 2 + v.x / v.z * f, s.height / 2 - v.y / v.z * f);
  }

  /// Noktanın ekran konumu; kameranın arkasındaysa null.
  Offset? project(Vec3 p, Size s) {
    final v = toView(p);
    return v.z < near ? null : viewToScreen(v, s);
  }

  /// Ekran noktasından dünyaya ışın.
  Ray ray(Offset o, Size s) {
    final f = focal(s);
    final dir =
        right * (o.dx - s.width / 2) +
        upVec * (s.height / 2 - o.dy) +
        forward * f;
    return Ray(eye, dir.normalized);
  }

  /// Kameranın önündeki parçayı bırakır (Sutherland–Hodgman, tek düzlem).
  /// Girdi ve çıktı kamera uzayında.
  static List<Vec3> clipNear(List<Vec3> poly) {
    final out = <Vec3>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final ina = a.z >= near, inb = b.z >= near;
      if (ina) out.add(a);
      if (ina != inb) {
        final t = (near - a.z) / (b.z - a.z);
        out.add(a + (b - a) * t);
      }
    }
    return out;
  }
}

/// Işının mobilya kutusuna çarptığı mesafe; çarpmıyorsa null.
double? rayHitFurniture(Ray r, Furniture f) {
  final c = math.cos(f.angle), s = math.sin(f.angle);
  // Kutunun yerel eksenlerine çevir (plan dönüşünün tersi).
  Vec3 local(Vec3 v) => Vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c);
  final o = local(r.origin - Vec3(f.x, f.height / 2, f.y));
  final d = local(r.dir);
  final half = [f.width / 2, f.height / 2, f.depth / 2];
  final oo = [o.x, o.y, o.z], dd = [d.x, d.y, d.z];
  var tMin = -double.infinity, tMax = double.infinity;
  for (var i = 0; i < 3; i++) {
    if (dd[i].abs() < 1e-12) {
      if (oo[i].abs() > half[i]) return null;
      continue;
    }
    var t1 = (-half[i] - oo[i]) / dd[i], t2 = (half[i] - oo[i]) / dd[i];
    if (t1 > t2) (t1, t2) = (t2, t1);
    tMin = math.max(tMin, t1);
    tMax = math.min(tMax, t2);
    if (tMin > tMax) return null;
  }
  if (tMax < 0) return null;
  return tMin >= 0 ? tMin : tMax;
}

/// Ekranda dokunulan en yakın mobilya. Halılar en son seçilir.
Furniture? pickFurniture(Ray r, List<Furniture> items) {
  Furniture? best;
  var bestT = double.infinity;
  for (final pass in [false, true]) {
    for (final f in items.where((f) => f.kind.overlaps == pass)) {
      final t = rayHitFurniture(r, f);
      if (t != null && t < bestT) {
        best = f;
        bestT = t;
      }
    }
    if (best != null) return best;
  }
  return null;
}
