import 'dart:math' as math;

/// Zemin düzleminde metre cinsinden bir nokta.
class Vec2 {
  const Vec2(this.x, this.y);
  final double x;
  final double y;

  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  double get length => math.sqrt(x * x + y * y);

  @override
  bool operator ==(Object other) =>
      other is Vec2 && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Vec2($x, $y)';
}

/// Shoelace formülüyle çokgen alanı (m²). Köşe sırası önemsiz.
double polygonArea(List<Vec2> pts) {
  if (pts.length < 3) return 0;
  var sum = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final a = pts[i];
    final b = pts[(i + 1) % pts.length];
    sum += a.x * b.y - b.x * a.y;
  }
  return sum.abs() / 2;
}

/// Kapalı çokgenin çevresi (m).
double polygonPerimeter(List<Vec2> pts) {
  if (pts.length < 2) return 0;
  var sum = 0.0;
  for (var i = 0; i < pts.length; i++) {
    sum += (pts[(i + 1) % pts.length] - pts[i]).length;
  }
  return sum;
}

/// Çokgeni saran dikdörtgen: (minX, minY, maxX, maxY).
({double minX, double minY, double maxX, double maxY}) bounds(List<Vec2> pts) {
  var minX = double.infinity, minY = double.infinity;
  var maxX = -double.infinity, maxY = -double.infinity;
  for (final p in pts) {
    minX = math.min(minX, p.x);
    minY = math.min(minY, p.y);
    maxX = math.max(maxX, p.x);
    maxY = math.max(maxY, p.y);
  }
  return (minX: minX, minY: minY, maxX: maxX, maxY: maxY);
}

/// Çokgeni sol üst köşesi (0, 0) olacak şekilde kaydırır.
List<Vec2> normalized(List<Vec2> pts) {
  if (pts.isEmpty) return pts;
  final b = bounds(pts);
  return [for (final p in pts) Vec2(p.x - b.minX, p.y - b.minY)];
}
