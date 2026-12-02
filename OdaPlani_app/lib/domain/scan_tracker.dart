import 'dart:math' as math;

import 'geometry.dart';
import 'models/furniture.dart';
import 'plan_edit.dart';

/// Tek bir karede görülen eşya (SceneDetector.kt). Konumlar ARCore dünyasında,
/// zemin düzleminde (x, z) metre.
class Sighting {
  const Sighting({
    required this.label,
    required this.score,
    required this.front,
    required this.dir,
    required this.width,
    this.height,
  });

  /// COCO sınıf adı (ör. "couch").
  final String label;
  final double score;

  /// Eşyanın kameraya bakan alt kenarının ortası.
  final Vec2 front;

  /// Kameradan eşyaya yatay birim yön.
  final Vec2 dir;
  final double width;

  /// Tepesi görünmüyorsa null.
  final double? height;

  static Sighting? fromMap(Map<Object?, Object?> m) {
    List<double> nums(Object? v) => [
      for (final n in (v as List? ?? const [])) (n as num).toDouble(),
    ];
    final front = nums(m['front']), dir = nums(m['dir']);
    final label = m['label'];
    if (front.length != 2 || dir.length != 2 || label is! String) return null;
    return Sighting(
      label: label,
      score: (m['score'] as num?)?.toDouble() ?? 0,
      front: Vec2(front[0], front[1]),
      dir: Vec2(dir[0], dir[1]),
      width: (m['width'] as num?)?.toDouble() ?? 0,
      height: (m['height'] as num?)?.toDouble(),
    );
  }
}

/// COCO sınıfını katalog türüne çevirir; odayla ilgisizse null.
FurnitureKind? kindForLabel(String label, double width) => switch (label) {
  'chair' => FurnitureKind.chair,
  'couch' => width < 1.2 ? FurnitureKind.armchair : FurnitureKind.sofa,
  'bed' => width < 1.25 ? FurnitureKind.singleBed : FurnitureKind.doubleBed,
  'dining table' => FurnitureKind.diningTable,
  'tv' => FurnitureKind.tvUnit,
  'refrigerator' => FurnitureKind.fridge,
  'potted plant' => FurnitureKind.plant,
  'toilet' || 'sink' || 'oven' || 'bench' => FurnitureKind.generic,
  _ => null,
};

/// Birden çok karede görülerek ortalaması alınan eşya tahmini.
class TrackedObject {
  TrackedObject({
    required this.kind,
    required this.center,
    required this.width,
    required this.depth,
    required this.height,
    required this.angle,
    this.hits = 1,
  });

  FurnitureKind kind;
  Vec2 center;
  double width;
  double depth;
  double height;

  /// Plan açısı (radyan), [orientedRect] ile aynı anlamda.
  double angle;
  int hits;

  /// Tek karelik yanlış tespitleri ayıklamak için en az iki kez görülmeli.
  bool get confirmed => hits >= 2;

  List<Vec2> get corners =>
      orientedRect(center.x, center.y, width, depth, angle);
}

/// Karelerden gelen tespitleri aynı eşyada birleştirir.
class ScanTracker {
  final List<TrackedObject> objects = [];

  /// Ağırlıklı ortalamada geçmişin en fazla bu kadar karesi sayılır; böylece
  /// yaklaşınca gelen daha iyi ölçümler eskiyi düzeltebilir.
  static const _maxWeight = 8;

  void add(Sighting s) {
    final width = s.width.clamp(0.3, 3.5).toDouble();
    final kind = kindForLabel(s.label, width);
    if (kind == null) return;
    final depth = kind == FurnitureKind.generic
        ? width
        : math.min(kind.depth, math.max(width, 0.3));
    final height = (s.height ?? kind.height).clamp(0.2, 2.6).toDouble();
    final center = Vec2(
      s.front.x + s.dir.x * depth / 2,
      s.front.y + s.dir.y * depth / 2,
    );
    // Derinlik ekseni bakış yönünde: (-sin a, cos a) = dir.
    final angle = math.atan2(-s.dir.x, s.dir.y);

    final match = _nearest(kind, center, width);
    if (match == null) {
      objects.add(
        TrackedObject(
          kind: kind,
          center: center,
          width: width,
          depth: depth,
          height: height,
          angle: angle,
        ),
      );
      return;
    }
    final w = math.min(match.hits, _maxWeight).toDouble();
    double avg(double a, double b) => (a * w + b) / (w + 1);
    match
      ..center = Vec2(
        avg(match.center.x, center.x),
        avg(match.center.y, center.y),
      )
      ..width = avg(match.width, width)
      ..depth = avg(match.depth, depth)
      ..height = avg(match.height, height)
      ..hits += 1;
    // Yatak tek/çift, kanepe/koltuk: ortalama genişliğe göre yeniden karar.
    final refined = kindForLabel(s.label, match.width);
    if (refined != null) match.kind = refined;
  }

  TrackedObject? _nearest(FurnitureKind kind, Vec2 c, double width) {
    TrackedObject? best;
    var bestD = double.infinity;
    for (final o in objects) {
      if (!_sameGroup(o.kind, kind)) continue;
      final d = (o.center - c).length;
      final limit = math.max(0.6, math.max(o.width, width) / 2);
      if (d < limit && d < bestD) {
        best = o;
        bestD = d;
      }
    }
    return best;
  }

  static bool _sameGroup(FurnitureKind a, FurnitureKind b) {
    const beds = {FurnitureKind.singleBed, FurnitureKind.doubleBed};
    const seats = {FurnitureKind.sofa, FurnitureKind.armchair};
    return a == b ||
        (beds.contains(a) && beds.contains(b)) ||
        (seats.contains(a) && seats.contains(b));
  }

  void clear() => objects.clear();
}

/// Onaylı tahminleri plan koordinatına taşır: [origin] ölçülen köşelerin
/// normalize edilirken çıkarılan sol üst noktası. Odanın dışında kalanlar
/// atılır; açılar duvara paralel olacak şekilde düzeltilir.
List<TrackedObject> objectsInRoom(
  List<TrackedObject> objects,
  List<Vec2> room,
  Vec2 origin,
) {
  final wall = room.length >= 2
      ? math.atan2(room[1].y - room[0].y, room[1].x - room[0].x)
      : 0.0;
  return [
    for (final o in objects.where((o) => o.confirmed))
      if (containsPoint(room, o.center - origin))
        TrackedObject(
          kind: o.kind,
          center: Vec2(
            snapTo(o.center.x - origin.x, 0.05),
            snapTo(o.center.y - origin.y, 0.05),
          ),
          width: snapTo(o.width, 0.05),
          depth: snapTo(o.depth, 0.05),
          height: snapTo(o.height, 0.05),
          angle: alignToWall(o.angle, wall),
          hits: o.hits,
        ),
  ];
}

/// Açıyı duvar yönünün 90° katlarından en yakınına yuvarlar.
double alignToWall(double angle, double wall) {
  const q = math.pi / 2;
  final k = ((angle - wall) / q).round();
  final a = wall + k * q;
  final full = 2 * math.pi;
  return ((a % full) + full) % full;
}
