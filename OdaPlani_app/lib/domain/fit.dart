import 'dart:math' as math;

import 'geometry.dart';
import 'models/furniture.dart';
import 'plan_edit.dart';

typedef Box = ({double minX, double minY, double maxX, double maxY});

const _eps = 1e-6;

/// Kutu odanın içinde mi: dört köşesi içeride ve hiçbir duvar köşesi
/// kutunun içine girmiyor (L biçimli odalarda içbükey köşe için).
bool boxInsideRoom(List<Vec2> room, Box b) {
  final shrink = (
    minX: b.minX + _eps,
    minY: b.minY + _eps,
    maxX: b.maxX - _eps,
    maxY: b.maxY - _eps,
  );
  final corners = [
    Vec2(shrink.minX, shrink.minY),
    Vec2(shrink.maxX, shrink.minY),
    Vec2(shrink.maxX, shrink.maxY),
    Vec2(shrink.minX, shrink.maxY),
  ];
  if (!corners.every((c) => containsPoint(room, c))) return false;
  return !room.any(
    (v) =>
        v.x > shrink.minX &&
        v.x < shrink.maxX &&
        v.y > shrink.minY &&
        v.y < shrink.maxY,
  );
}

/// İki kutu üst üste biniyor mu (değmek sayılmaz).
bool boxesOverlap(Box a, Box b) =>
    a.minX < b.maxX - _eps &&
    b.minX < a.maxX - _eps &&
    a.minY < b.maxY - _eps &&
    b.minY < a.maxY - _eps;

/// Duvar dışına taşan ya da başka mobilyayla çakışan mobilyaların id'leri.
Set<int> invalidFurniture(List<Vec2> room, List<Furniture> items) {
  final bad = <int>{};
  for (final f in items) {
    if (!boxInsideRoom(room, f.rect)) bad.add(f.id);
  }
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      final a = items[i], b = items[j];
      if (a.kind.overlaps || b.kind.overlaps) continue;
      if (boxesOverlap(a.rect, b.rect)) bad.addAll([a.id, b.id]);
    }
  }
  return bad;
}

/// [spanX] × [spanY] boyutundaki mobilya için odada boş yer arar; odanın
/// ortasına en yakın uygun merkezi döndürür, yoksa null (sığmıyor).
Vec2? findSpot(
  List<Vec2> room,
  List<Furniture> others,
  double spanX,
  double spanY, {
  bool overlaps = false,
  double step = 0.05,
}) {
  if (room.length < 3) return null;
  final b = bounds(room);
  final cx = (b.minX + b.maxX) / 2, cy = (b.minY + b.maxY) / 2;
  final candidates = <Vec2>[];
  for (var y = b.minY + spanY / 2; y <= b.maxY - spanY / 2 + _eps; y += step) {
    for (
      var x = b.minX + spanX / 2;
      x <= b.maxX - spanX / 2 + _eps;
      x += step
    ) {
      candidates.add(Vec2(snapTo(x, step), snapTo(y, step)));
    }
  }
  candidates.sort(
    (p, q) => (math.pow(p.x - cx, 2) + math.pow(p.y - cy, 2)).compareTo(
      math.pow(q.x - cx, 2) + math.pow(q.y - cy, 2),
    ),
  );

  for (final c in candidates) {
    final box = (
      minX: c.x - spanX / 2,
      minY: c.y - spanY / 2,
      maxX: c.x + spanX / 2,
      maxY: c.y + spanY / 2,
    );
    if (!boxInsideRoom(room, box)) continue;
    if (!overlaps &&
        others.any((o) => !o.kind.overlaps && boxesOverlap(o.rect, box))) {
      continue;
    }
    return c;
  }
  return null;
}

/// Mobilyaların kapladığı zemin oranı (halılar hariç), 0–1.
double occupiedRatio(List<Vec2> room, List<Furniture> items) {
  final area = polygonArea(room);
  if (area == 0) return 0;
  final used = items
      .where((f) => !f.kind.overlaps)
      .fold(0.0, (s, f) => s + f.footprint);
  return (used / area).clamp(0, 1);
}
