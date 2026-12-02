import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/geometry.dart';
import '../format.dart';
import '../themes/app_theme.dart';

/// Metre ↔ ekran dönüşümü (y aşağı, ikisinde de).
class PlanTransform {
  const PlanTransform(this.scale, this.origin);

  /// Piksel / metre.
  final double scale;
  final Offset origin;

  Offset toScreen(Vec2 v) => origin + Offset(v.x, v.y) * scale;
  Vec2 toWorld(Offset o) {
    final d = (o - origin) / scale;
    return Vec2(d.dx, d.dy);
  }

  /// Çokgeni [size] içine [padding] boşlukla ortalayarak sığdırır.
  static PlanTransform fit(List<Vec2> pts, Size size, {double padding = 72}) {
    if (pts.length < 2) return PlanTransform(60, Offset(padding, padding));
    final b = bounds(pts);
    final w = math.max(b.maxX - b.minX, 0.5),
        h = math.max(b.maxY - b.minY, 0.5);
    final s = math.min(
      (size.width - padding * 2) / w,
      (size.height - padding * 2) / h,
    );
    final ox = (size.width - w * s) / 2 - b.minX * s;
    final oy = (size.height - h * s) / 2 - b.minY * s;
    return PlanTransform(s, Offset(ox, oy));
  }
}

/// [i]. kenarın ölçü yazısının ekrandaki merkezi (çokgenin dışına doğru).
/// Yazı yaklaşık 56×18 px; normal yönündeki yarı boyu kadar ek boşluk bırakır.
Offset dimensionAnchor(PlanTransform t, List<Vec2> pts, int i) {
  final a = t.toScreen(pts[i]), b = t.toScreen(pts[(i + 1) % pts.length]);
  final n = _outward(t, pts, a, b);
  final gap = 16 + n.dx.abs() * 28 + n.dy.abs() * 9;
  return (a + b) / 2 + n * gap;
}

Offset _outward(PlanTransform t, List<Vec2> pts, Offset a, Offset b) {
  final d = b - a;
  if (d.distance == 0) return Offset.zero;
  // y aşağı eksende işaretli alan > 0 ise (dy, -dx) dışarı bakar.
  final n = Offset(d.dy, -d.dx) / d.distance;
  return _signedArea(pts) >= 0 ? n : -n;
}

double _signedArea(List<Vec2> pts) {
  var sum = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final a = pts[i], b = pts[(i + 1) % pts.length];
    sum += a.x * b.y - b.x * a.y;
  }
  return sum / 2;
}

/// Mimari plan çizimi: ızgara, duvarlar, ölçü çizgileri, köşe tutamaçları.
class PlanPainter extends CustomPainter {
  PlanPainter({
    required this.points,
    required this.transform,
    required this.palette,
    required this.labelStyle,
    this.editing = false,
    this.selected,
    this.extra,
  });

  final List<Vec2> points;
  final PlanTransform transform;
  final OdaPalette palette;
  final TextStyle labelStyle;
  final bool editing;
  final int? selected;

  /// Duvarların üstüne ek çizim (mobilyalar için).
  final void Function(Canvas canvas, PlanTransform t)? extra;

  @override
  void paint(Canvas canvas, Size size) {
    final t = transform, p = palette;
    _grid(canvas, size);
    if (points.length < 3) return;

    final screen = [for (final v in points) t.toScreen(v)];
    final path = Path()..addPolygon(screen, true);
    canvas.drawPath(path, Paint()..color = p.card);
    extra?.call(canvas, t);
    canvas.drawPath(
      path,
      Paint()
        ..color = p.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.miter,
    );

    for (var i = 0; i < points.length; i++) {
      _dimension(canvas, i, screen[i], screen[(i + 1) % screen.length]);
    }

    if (!editing) return;
    for (var i = 0; i < screen.length; i++) {
      // Kenar ortasında "köşe ekle" tutamacı
      final mid = (screen[i] + screen[(i + 1) % screen.length]) / 2;
      canvas.drawCircle(mid, 9, Paint()..color = p.paper);
      canvas.drawCircle(
        mid,
        9,
        Paint()
          ..color = p.inkSoft
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final plus = Paint()
        ..color = p.inkSoft
        ..strokeWidth = 1.5;
      canvas.drawLine(mid - const Offset(4, 0), mid + const Offset(4, 0), plus);
      canvas.drawLine(mid - const Offset(0, 4), mid + const Offset(0, 4), plus);
    }
    for (var i = 0; i < screen.length; i++) {
      final sel = i == selected;
      canvas.drawCircle(screen[i], sel ? 13 : 10, Paint()..color = p.tape);
      canvas.drawCircle(
        screen[i],
        sel ? 13 : 10,
        Paint()
          ..color = p.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  void _grid(Canvas canvas, Size size) {
    final t = transform;
    final minor = Paint()
      ..color = palette.grid.withValues(alpha: 0.5)
      ..strokeWidth = 0.6;
    final major = Paint()
      ..color = palette.grid
      ..strokeWidth = 1;
    final step = 0.5 * t.scale;
    if (step < 6) return;
    final startX = t.origin.dx % step, startY = t.origin.dy % step;
    final firstXi = ((startX - t.origin.dx) / step).round();
    final firstYi = ((startY - t.origin.dy) / step).round();
    var k = firstXi;
    for (var x = startX; x < size.width; x += step, k++) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        k.isEven ? major : minor,
      );
    }
    k = firstYi;
    for (var y = startY; y < size.height; y += step, k++) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        k.isEven ? major : minor,
      );
    }
  }

  void _dimension(Canvas canvas, int i, Offset a, Offset b) {
    final p = palette;
    final n = _outward(transform, points, a, b);
    final line = Paint()
      ..color = p.dimension
      ..strokeWidth = 1.2;
    final a2 = a + n * 14, b2 = b + n * 14;
    canvas.drawLine(a2, b2, line);
    // Uç işaretleri (mimari eğik çizgi)
    final d = (b - a);
    if (d.distance > 0) {
      final u = d / d.distance;
      final tick = (u + n) * 5;
      canvas.drawLine(a2 - tick, a2 + tick, line);
      canvas.drawLine(b2 - tick, b2 + tick, line);
    }
    canvas.drawLine(a + n * 4, a + n * 18, line..strokeWidth = 0.8);
    canvas.drawLine(b + n * 4, b + n * 18, line);

    final len = (points[(i + 1) % points.length] - points[i]).length;
    final tp = TextPainter(
      text: TextSpan(
        text: meters(len),
        style: labelStyle.copyWith(
          color: p.dimension,
          fontWeight: FontWeight.w700,
          fontFeatures: AppTheme.figures,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final c = dimensionAnchor(transform, points, i);
    final r = Rect.fromCenter(
      center: c,
      width: tp.width + 8,
      height: tp.height + 2,
    );
    canvas.drawRect(r, Paint()..color = p.paper);
    tp.paint(canvas, r.topLeft + const Offset(4, 1));
  }

  @override
  bool shouldRepaint(PlanPainter old) =>
      old.points != points ||
      old.transform != transform ||
      old.selected != selected ||
      old.editing != editing ||
      old.extra != extra ||
      old.palette != palette;
}
