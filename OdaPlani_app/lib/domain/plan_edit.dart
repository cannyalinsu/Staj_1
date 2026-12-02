import 'dart:math' as math;

import 'geometry.dart';

/// Plan düzenleme için saf geometri işlemleri. Hepsi yeni liste döndürür.

/// Değeri [step] katına yuvarlar (ör. 5 cm).
double snapTo(double v, double step) => (v / step).round() * step;

/// [i]. köşeyi [p]'ye taşır. Komşu köşelerden biriyle x ya da y farkı
/// [axisSnap]'ten küçükse o eksene hizalar (dik duvar), sonra ızgaraya oturtur.
List<Vec2> moveCorner(
  List<Vec2> pts,
  int i,
  Vec2 p, {
  double grid = 0.05,
  double axisSnap = 0.12,
}) {
  var x = snapTo(p.x, grid), y = snapTo(p.y, grid);
  final n = pts.length;
  for (final j in [(i - 1 + n) % n, (i + 1) % n]) {
    final q = pts[j];
    if ((q.x - p.x).abs() < axisSnap) x = q.x;
    if ((q.y - p.y).abs() < axisSnap) y = q.y;
  }
  return [for (var k = 0; k < n; k++) k == i ? Vec2(x, y) : pts[k]];
}

/// [i]. kenarın (i → i+1) ortasına köşe ekler; yeni köşenin indeksi i+1.
List<Vec2> insertCorner(List<Vec2> pts, int i) {
  final a = pts[i], b = pts[(i + 1) % pts.length];
  return [...pts]..insert(i + 1, Vec2((a.x + b.x) / 2, (a.y + b.y) / 2));
}

/// Köşe siler; üçgenden az köşe kalacaksa değiştirmez.
List<Vec2> removeCorner(List<Vec2> pts, int i) =>
    pts.length <= 3 ? pts : ([...pts]..removeAt(i));

/// [i]. kenarı [length] metre yapar: kenarın bitiş köşesi kenar yönünde kayar.
List<Vec2> setEdgeLength(List<Vec2> pts, int i, double length) {
  final j = (i + 1) % pts.length;
  final a = pts[i], d = pts[j] - a;
  final len = d.length;
  if (len == 0 || length <= 0) return pts;
  final k = length / len;
  final moved = Vec2(a.x + d.x * k, a.y + d.y * k);
  return [for (var m = 0; m < pts.length; m++) m == j ? moved : pts[m]];
}

/// AR ölçümünün küçük açı hatalarını düzeltir: en uzun kenarı yatay yapacak
/// şekilde döndürür, sonra yataya/dikeye [tolDeg] dereceden yakın kenarları
/// tam yatay/dikey yapar.
List<Vec2> squareUp(List<Vec2> pts, {double tolDeg = 12}) {
  final n = pts.length;
  if (n < 3) return pts;

  var longest = 0;
  for (var i = 1; i < n; i++) {
    if (_edge(pts, i).length > _edge(pts, longest).length) longest = i;
  }
  final e = _edge(pts, longest);
  final ang = -math.atan2(e.y, e.x);
  final c = math.cos(ang), s = math.sin(ang);
  final r = [for (final p in pts) Vec2(p.x * c - p.y * s, p.x * s + p.y * c)];

  final xs = [for (final p in r) p.x];
  final ys = [for (final p in r) p.y];
  final tol = math.tan(tolDeg * math.pi / 180);
  for (var i = 0; i < n; i++) {
    final j = (i + 1) % n;
    final dx = (xs[j] - xs[i]).abs(), dy = (ys[j] - ys[i]).abs();
    if (dy <= dx * tol) {
      final m = (ys[i] + ys[j]) / 2;
      ys[i] = m;
      ys[j] = m;
    } else if (dx <= dy * tol) {
      final m = (xs[i] + xs[j]) / 2;
      xs[i] = m;
      xs[j] = m;
    }
  }
  return normalized([for (var i = 0; i < n; i++) Vec2(xs[i], ys[i])]);
}

Vec2 _edge(List<Vec2> pts, int i) => pts[(i + 1) % pts.length] - pts[i];

/// Nokta çokgenin içinde mi (ışın atma).
bool containsPoint(List<Vec2> pts, Vec2 p) {
  var inside = false;
  for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    final a = pts[i], b = pts[j];
    if ((a.y > p.y) != (b.y > p.y) &&
        p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
  }
  return inside;
}

/// Kenarlar kendini kesiyor mu (sürüklemede geçersiz şekli engellemek için).
bool selfIntersects(List<Vec2> pts) {
  final n = pts.length;
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      if ((i + 1) % n == j || (j + 1) % n == i) continue; // komşu kenarlar
      if (_segmentsCross(pts[i], pts[(i + 1) % n], pts[j], pts[(j + 1) % n])) {
        return true;
      }
    }
  }
  return false;
}

bool _segmentsCross(Vec2 a, Vec2 b, Vec2 c, Vec2 d) {
  double cross(Vec2 o, Vec2 p, Vec2 q) =>
      (p.x - o.x) * (q.y - o.y) - (p.y - o.y) * (q.x - o.x);
  final d1 = cross(c, d, a), d2 = cross(c, d, b);
  final d3 = cross(a, b, c), d4 = cross(a, b, d);
  return ((d1 > 0) != (d2 > 0)) &&
      ((d3 > 0) != (d4 > 0)) &&
      d1 != 0 &&
      d2 != 0 &&
      d3 != 0 &&
      d4 != 0;
}
