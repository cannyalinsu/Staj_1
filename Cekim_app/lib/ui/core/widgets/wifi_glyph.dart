import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Kalın, alt-sağa doğru derinliği olan Wi-Fi simgesi. [bars] kaç yayın
/// dolu olacağını söyler (0–3); boş yaylar soluk çizilir.
class WifiGlyph extends StatelessWidget {
  const WifiGlyph({
    super.key,
    required this.size,
    required this.color,
    this.bars = 3,
    this.glow = true,
  });

  final double size;
  final Color color;
  final int bars;
  final bool glow;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _GlyphPainter(color, bars, glow)),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.color, this.bars, this.glow);
  final Color color;
  final int bars;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final center = Offset(w * 0.47, w * 0.78);
    final stroke = w * 0.1;
    final depth = Offset(w * 0.035, w * 0.045);
    final face = Color.lerp(color, Colors.white, 0.45)!;
    final side = Color.lerp(color, Colors.black, 0.4)!;
    final empty = Color.lerp(color, Colors.white, 0.8)!;
    final emptySide = Color.lerp(color, Colors.white, 0.55)!;

    if (glow) {
      canvas.drawCircle(
        Offset(w * 0.5, w * 0.55),
        w * 0.42,
        Paint()
          ..color = Color.lerp(color, Colors.white, 0.55)!.withValues(alpha: 0.55)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.12),
      );
    }

    void shape(Offset o, Color c, int i) {
      if (i == 0) {
        canvas.drawCircle(center + o, w * 0.075, Paint()..color = c);
        return;
      }
      final r = w * (0.06 + 0.17 * i);
      canvas.drawArc(
        Rect.fromCircle(center: center + o, radius: r),
        math.pi * 1.25,
        math.pi * 0.5,
        false,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }

    for (var i = 0; i <= 3; i++) {
      final on = i <= bars;
      // Derinlik: aynı şekil kaydırılarak üst üste.
      for (var t = 1.0; t > 0; t -= 0.1) {
        shape(depth * t, on ? side : emptySide, i);
      }
      shape(Offset.zero, on ? face : empty, i);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.color != color || old.bars != bars || old.glow != glow;
}
