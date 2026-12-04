import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../themes/app_theme.dart';
import 'surfaces.dart';

/// Halka gösterge: ortada büyük sayı, altında aralıklı etiket. Değer
/// değiştikçe yay yeni değere akar.
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.value,
    required this.display,
    required this.label,
    required this.color,
    this.unit,
    this.size = 112,
  });

  /// 0..1 doluluk.
  final double value;
  final String display;
  final String? unit;
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: value.clamp(0, 1).toDouble()),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => CustomPaint(
            size: Size.square(size),
            painter: _RingPainter(v, color, p.track),
            child: child,
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: FittedBox(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Text.rich(
                    TextSpan(
                      text: display,
                      style: AppTheme.number(p, size * 0.36),
                      children: [
                        if (unit != null)
                          TextSpan(
                            text: unit,
                            style: AppTheme.number(p, size * 0.17),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        SectionLabel(label, size: 12),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track);

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.075;
    final rect = (Offset.zero & size).deflate(w / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      base
        ..color = color
        ..strokeCap = StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}
