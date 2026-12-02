import 'dart:math' as math;

import 'geometry.dart';
import 'models/furniture.dart';
import 'plan_edit.dart';

const _eps = 1e-6;

/// Dışbükey dörtgeni merkezine doğru biraz küçültür (değmek taşma sayılmasın).
List<Vec2> _shrink(List<Vec2> quad) {
  final cx = quad.fold(0.0, (s, p) => s + p.x) / quad.length;
  final cy = quad.fold(0.0, (s, p) => s + p.y) / quad.length;
  return [
    for (final p in quad)
      Vec2(
        p.x + (cx - p.x).sign * _eps * 10,
        p.y + (cy - p.y).sign * _eps * 10,
      ),
  ];
}

/// Nokta dışbükey dörtgenin içinde mi (kenar üstü hariç).
bool _insideConvex(List<Vec2> quad, Vec2 p) {
  var sign = 0;
  for (var i = 0; i < quad.length; i++) {
    final a = quad[i], b = quad[(i + 1) % quad.length];
    final cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
    if (cross.abs() < _eps) return false;
    final s = cross > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (s != sign) {
      return false;
    }
  }
  return true;
}

/// Mobilya tabanı odanın içinde mi: dört köşesi içeride ve hiçbir duvar
/// köşesi tabanın içine girmiyor (L biçimli odalarda içbükey köşe için).
bool quadInsideRoom(List<Vec2> room, List<Vec2> quad) {
  final q = _shrink(quad);
  if (!q.every((c) => containsPoint(room, c))) return false;
  return !room.any((v) => _insideConvex(q, v));
}

/// İki dışbükey dörtgen üst üste biniyor mu (ayırıcı eksen testi; değmek
/// sayılmaz).
bool quadsOverlap(List<Vec2> a, List<Vec2> b) {
  for (final poly in [a, b]) {
    for (var i = 0; i < poly.length; i++) {
      final p = poly[i], q = poly[(i + 1) % poly.length];
      final nx = -(q.y - p.y), ny = q.x - p.x;
      double minA = double.infinity, maxA = -double.infinity;
      double minB = double.infinity, maxB = -double.infinity;
      for (final v in a) {
        final d = v.x * nx + v.y * ny;
        minA = math.min(minA, d);
        maxA = math.max(maxA, d);
      }
      for (final v in b) {
        final d = v.x * nx + v.y * ny;
        minB = math.min(minB, d);
        maxB = math.max(maxB, d);
      }
      final len = math.sqrt(nx * nx + ny * ny);
      if (maxA - minB <= _eps * len || maxB - minA <= _eps * len) {
        return false;
      }
    }
  }
  return true;
}

/// Duvar dışına taşan ya da başka mobilyayla çakışan mobilyaların id'leri.
Set<int> invalidFurniture(List<Vec2> room, List<Furniture> items) {
  final bad = <int>{};
  final corners = {for (final f in items) f.id: f.corners};
  for (final f in items) {
    if (!quadInsideRoom(room, corners[f.id]!)) bad.add(f.id);
  }
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      final a = items[i], b = items[j];
      if (a.kind.overlaps || b.kind.overlaps) continue;
      if (quadsOverlap(corners[a.id]!, corners[b.id]!)) {
        bad.addAll([a.id, b.id]);
      }
    }
  }
  return bad;
}

/// [width] × [depth] boyutundaki, [angle] açılı mobilya için odada boş yer
/// arar; odanın ortasına en yakın uygun merkezi döndürür, yoksa null.
Vec2? findSpot(
  List<Vec2> room,
  List<Furniture> others,
  double width,
  double depth, {
  double angle = 0,
  bool overlaps = false,
  double step = 0.05,
}) {
  if (room.length < 3) return null;
  final b = bounds(room);
  final cx = (b.minX + b.maxX) / 2, cy = (b.minY + b.maxY) / 2;
  final candidates = <Vec2>[];
  for (var y = b.minY; y <= b.maxY + _eps; y += step) {
    for (var x = b.minX; x <= b.maxX + _eps; x += step) {
      candidates.add(Vec2(snapTo(x, step), snapTo(y, step)));
    }
  }
  candidates.sort(
    (p, q) => (math.pow(p.x - cx, 2) + math.pow(p.y - cy, 2)).compareTo(
      math.pow(q.x - cx, 2) + math.pow(q.y - cy, 2),
    ),
  );
  final blockers = [
    for (final o in others)
      if (!o.kind.overlaps) o.corners,
  ];

  for (final c in candidates) {
    final quad = orientedRect(c.x, c.y, width, depth, angle);
    if (!quadInsideRoom(room, quad)) continue;
    if (!overlaps && blockers.any((o) => quadsOverlap(o, quad))) continue;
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
