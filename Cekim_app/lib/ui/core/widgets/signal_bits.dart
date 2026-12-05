import 'package:material_ui/material_ui.dart';

import '../../../domain/heat_field.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/signal.dart';
import '../themes/app_theme.dart';

/// Zayıf→güçlü ısı ölçeği.
class HeatLegend extends StatelessWidget {
  const HeatLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    final style = AppText.small.copyWith(color: p.inkSoft);
    return Row(
      children: [
        Text('Zayıf', style: style),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: LinearGradient(
                colors: [for (var v = -88.0; v <= -45; v += 7) p.heat(v)],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('Güçlü', style: style),
      ],
    );
  }
}

/// Oda satırı: renk karesi, ad, ortalama.
class RoomRow extends StatelessWidget {
  const RoomRow({super.key, required this.room, required this.field});
  final Room room;
  final HeatField field;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    final avg = field.roomAverage(room);
    final measured = field.measured(room);
    final level = avg == null ? null : SignalLevel.of(avg);
    final color = level == null ? p.line : p.level(level);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: measured ? color : null,
              borderRadius: BorderRadius.circular(7),
              border: measured ? null : Border.all(color: color, width: 2.5),
            ),
            child: measured && level != null
                ? Icon(level.isOk ? Icons.check_rounded : Icons.priority_high_rounded, size: 18, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(room.name, style: AppText.label.copyWith(fontSize: 17)),
                Text(
                  level == null
                      ? 'Ölçülmedi'
                      : measured
                      ? level.label
                      : '${level.label} · tahmin',
                  style: AppText.small.copyWith(color: p.inkSoft),
                ),
              ],
            ),
          ),
          if (avg != null)
            Text(dbm(avg), style: AppText.label.copyWith(fontSize: 17, color: p.ink)),
        ],
      ),
    );
  }
}

/// Öneri kutusu.
class AdviceBox extends StatelessWidget {
  const AdviceBox({super.key, required this.advice});
  final Advice advice;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.lerp(p.bg, p.accent, 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(advice.hasSpot ? Icons.wifi_tethering_rounded : Icons.lightbulb_outline_rounded, color: p.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(advice.title, style: AppText.label.copyWith(fontSize: 17)),
                const SizedBox(height: 4),
                Text(advice.body, style: AppText.body.copyWith(fontSize: 15, color: p.inkSoft)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
