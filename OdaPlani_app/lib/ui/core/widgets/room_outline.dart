import 'package:material_ui/material_ui.dart';

import '../../../domain/geometry.dart';
import '../themes/app_theme.dart';

/// Oda çokgenini kutuya sığdırıp çizer; köşe noktaları metre sarısı.
class RoomOutline extends StatelessWidget {
  const RoomOutline({super.key, required this.polygon, this.strokeWidth = 2});

  final List<Vec2> polygon;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    return CustomPaint(
      painter: _OutlinePainter(polygon, p.ink, p.tape, strokeWidth),
      size: Size.infinite,
    );
  }
}

class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.pts, this.ink, this.tape, this.stroke);

  final List<Vec2> pts;
  final Color ink;
  final Color tape;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    if (pts.length < 3) return;
    final b = bounds(pts);
    final w = b.maxX - b.minX, h = b.maxY - b.minY;
    if (w <= 0 || h <= 0) return;
    final pad = stroke * 3;
    final scale = ((size.width - pad * 2) / w).clamp(
      0.0,
      (size.height - pad * 2) / h,
    );
    final ox = (size.width - w * scale) / 2, oy = (size.height - h * scale) / 2;
    Offset map(Vec2 v) =>
        Offset(ox + (v.x - b.minX) * scale, oy + (v.y - b.minY) * scale);

    final path = Path()..addPolygon([for (final v in pts) map(v)], true);
    canvas.drawPath(path, Paint()..color = ink.withValues(alpha: 0.06));
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.miter,
    );
    final dot = Paint()..color = tape;
    for (final v in pts) {
      canvas.drawCircle(map(v), stroke * 1.4, dot);
    }
  }

  @override
  bool shouldRepaint(_OutlinePainter old) =>
      old.pts != pts || old.ink != ink || old.tape != tape;
}
