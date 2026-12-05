import 'package:material_ui/material_ui.dart';

import '../../../../domain/heat_field.dart';
import '../../../../domain/models/plan.dart';
import '../../../../domain/signal.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/wifi_glyph.dart';
import '../../measure/views/measure_screen.dart';

/// Ölçüm sonu: büyük puan, oda halkaları, öneri.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.plan, required this.field});
  final Plan plan;
  final HeatField field;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static SignalLevel _levelFor(int score) => score >= 80
      ? SignalLevel.excellent
      : score >= 60
      ? SignalLevel.good
      : score >= 40
      ? SignalLevel.weak
      : SignalLevel.poor;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    final f = widget.field;
    final score = (f.coverage * 100).round();
    final level = _levelFor(score);
    final color = p.level(level);
    final advice = f.advice();
    final title = score >= 80
        ? 'Ev iyi çekiyor!'
        : score >= 50
        ? 'Çoğu yer iyi çekiyor'
        : 'Ev güçlendirici istiyor';

    final glyph = CurvedAnimation(parent: _c, curve: const Interval(0, 0.45, curve: Curves.easeOutBack));
    final count = CurvedAnimation(parent: _c, curve: const Interval(0.1, 0.75, curve: Curves.easeOutCubic));

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(p.bg, color, 0.32)!, p.bg],
            stops: const [0, 0.5],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 24),
                    child: Column(
                      children: [
                        ScaleTransition(
                          scale: Tween(begin: 0.6, end: 1.0).animate(glyph),
                          child: FadeTransition(
                            opacity: CurvedAnimation(parent: _c, curve: const Interval(0, 0.25)),
                            child: WifiGlyph(size: 210, color: color, bars: barsFor(level)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        AnimatedBuilder(
                          animation: count,
                          builder: (_, _) => Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: '${(score * count.value).round()}'),
                                TextSpan(text: '%', style: TextStyle(fontSize: 40, color: p.inkSoft)),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 96,
                              fontWeight: FontWeight.w800,
                              height: 1,
                              letterSpacing: -3,
                              color: p.ink,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                            semanticsLabel: 'Kapsama yüzde $score',
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(title, style: AppText.title, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        Text(
                          'Evin bu kadarı görüntülü arama için yeterli sinyal alıyor (-67 dBm ve üstü).',
                          style: AppText.body.copyWith(color: p.inkSoft),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 26),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            for (final (i, r) in widget.plan.rooms.indexed)
                              FadeTransition(
                                opacity: CurvedAnimation(
                                  parent: _c,
                                  curve: Interval(
                                    (0.45 + i * 0.06).clamp(0, 0.9),
                                    (0.65 + i * 0.06).clamp(0.2, 1),
                                  ),
                                ),
                                child: _RoomDot(room: r, field: f),
                              ),
                          ],
                        ),
                        const SizedBox(height: 26),
                        Text(advice.title, style: AppText.heading, textAlign: TextAlign.center),
                        const SizedBox(height: 6),
                        Text(
                          advice.body,
                          style: AppText.body.copyWith(fontSize: 15, color: p.inkSoft),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                PillButton(label: 'Haritaya dön', onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomDot extends StatelessWidget {
  const _RoomDot({required this.room, required this.field});
  final Room room;
  final HeatField field;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    final avg = field.roomAverage(room);
    final level = avg == null ? null : SignalLevel.of(avg);
    final measured = field.measured(room);
    final color = level == null ? p.line : p.level(level);
    return Semantics(
      label: '${room.name}: ${level?.label ?? 'ölçülmedi'}',
      excludeSemantics: true,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: measured ? color : null,
                border: measured ? null : Border.all(color: color, width: 3),
              ),
              child: level == null
                  ? null
                  : Icon(
                      level.isOk ? Icons.check_rounded : Icons.priority_high_rounded,
                      color: measured ? Colors.white : color,
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              room.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: AppText.small.copyWith(color: level == null ? p.inkSoft : p.ink),
            ),
          ],
        ),
      ),
    );
  }
}
