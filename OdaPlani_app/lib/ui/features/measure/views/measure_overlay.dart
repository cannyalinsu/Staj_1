import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/ar_frame.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';

/// Kamera görüntüsünün üstüne zemin, köşeler, kenar ölçüleri ve nişangâh çizer.
class MeasureOverlay extends StatelessWidget {
  const MeasureOverlay({
    super.key,
    required this.frame,
    required this.nearStart,
  });

  final ArFrame? frame;
  final bool nearStart;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _OverlayPainter(
        frame: frame,
        nearStart: nearStart,
        palette: OdaPalette.of(context),
        labelStyle: Theme.of(context).textTheme.labelMedium!,
      ),
    );
  }
}

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.frame,
    required this.nearStart,
    required this.palette,
    required this.labelStyle,
  });

  final ArFrame? frame;
  final bool nearStart;
  final OdaPalette palette;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;
    final center = size.center(Offset.zero);
    final p = palette;
    final onFloor = f?.aim != null;

    if (f != null && f.tracking) {
      _planes(canvas, f);
      _edges(canvas, f, center);
    }

    // Nişangâh
    final color = onFloor ? p.tape : p.paper.withValues(alpha: 0.8);
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(center, 3, Paint()..color = color);
  }

  void _planes(Canvas canvas, ArFrame f) {
    final fill = Paint()..color = palette.tape.withValues(alpha: 0.10);
    final line = Paint()
      ..color = palette.tape.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final poly in f.planes) {
      if (poly.length < 3) continue;
      final path = Path()..addPolygon(poly, true);
      canvas.drawPath(path, fill);
      canvas.drawPath(path, line);
    }
  }

  void _edges(Canvas canvas, ArFrame f, Offset center) {
    final pts = f.cornersOnScreen;
    final edge = Paint()
      ..color = palette.tape
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i + 1 < pts.length; i++) {
      final a = pts[i], b = pts[i + 1];
      if (a == null || b == null) continue;
      canvas.drawLine(a, b, edge);
      _label(canvas, (a + b) / 2, (f.corners[i + 1] - f.corners[i]).length);
    }

    // Son köşeden nişangâha canlı çizgi
    final last = pts.isEmpty ? null : pts.last;
    if (last != null && f.aim != null) {
      final target = nearStart ? (pts.first ?? center) : center;
      _dashed(canvas, last, target, edge..strokeWidth = 2.5);
      final aimTo = nearStart ? f.corners.first : f.aim!;
      _label(canvas, (last + target) / 2, (aimTo - f.corners.last).length);
    }

    for (final (i, o) in pts.indexed) {
      if (o == null) continue;
      canvas.drawCircle(o, 7, Paint()..color = palette.paper);
      canvas.drawCircle(
        o,
        7,
        Paint()
          ..color = palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (i == 0 && nearStart) {
        canvas.drawCircle(
          o,
          22,
          Paint()
            ..color = palette.tape
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      }
    }
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    final d = b - a;
    final len = d.distance;
    if (len < 1) return;
    final dir = d / len;
    for (var t = 0.0; t < len; t += 14) {
      canvas.drawLine(a + dir * t, a + dir * (t + 8).clamp(0, len), paint);
    }
  }

  void _label(Canvas canvas, Offset at, double meters_) {
    final tp = TextPainter(
      text: TextSpan(
        text: meters(meters_),
        style: labelStyle.copyWith(
          color: palette.paper,
          fontWeight: FontWeight.w700,
          fontFeatures: AppTheme.figures,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = Rect.fromCenter(
      center: at,
      width: tp.width + 14,
      height: tp.height + 6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(3)),
      Paint()..color = palette.ink.withValues(alpha: 0.85),
    );
    tp.paint(canvas, r.topLeft + const Offset(7, 3));
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.frame != frame || old.nearStart != nearStart;
}
