import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../features/home/view_models/home_view_model.dart';
import '../themes/app_theme.dart';

/// Ayın "barkodu": her gün ince bir çizgi; ödeme olan günler limon renkli ve
/// tutarla orantılı yükseklikte. Bugün çizginin altında küçük bir nokta var.
class MonthStrip extends StatelessWidget {
  const MonthStrip({super.key, required this.days, required this.today});

  final List<DayMark> days;
  final int today;

  @override
  Widget build(BuildContext context) {
    final palette = SubPalette.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: 64,
        width: double.infinity,
        child: CustomPaint(
          painter: _StripPainter(days: days, today: today, palette: palette),
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.days,
    required this.today,
    required this.palette,
  });

  final List<DayMark> days;
  final int today;
  final SubPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    const dotSpace = 10.0;
    final barArea = size.height - dotSpace;
    final slot = size.width / days.length;
    final barWidth = math.min(slot * 0.55, 6.0);
    final maxAmount = days.fold<double>(
      0,
      (m, d) => math.max(m, d.amountMinor),
    );

    final idle = Paint()..color = palette.line;
    final past = Paint()..color = palette.inkMuted.withValues(alpha: 0.55);
    final due = Paint()..color = palette.accent;
    final todayPaint = Paint()..color = palette.ink;

    for (final d in days) {
      final x = slot * (d.day - 1) + (slot - barWidth) / 2;
      double h;
      Paint paint;
      if (d.count == 0) {
        h = barArea * 0.18;
        paint = idle;
      } else {
        // En küçük ödeme bile görünsün; en büyüğü tüm yüksekliği alsın.
        final ratio = maxAmount > 0 ? d.amountMinor / maxAmount : 0.0;
        h = barArea * (0.4 + 0.6 * ratio);
        paint = d.day < today ? past : due;
      }
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, barArea - h, barWidth, h),
        Radius.circular(barWidth / 2),
      );
      canvas.drawRRect(rect, paint);
      if (d.day == today) {
        canvas.drawCircle(
          Offset(x + barWidth / 2, size.height - 3),
          2.5,
          todayPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.days != days || old.today != today || old.palette != palette;
}
