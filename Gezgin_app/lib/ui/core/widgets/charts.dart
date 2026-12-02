import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/stats.dart';
import '../format.dart';
import '../themes/app_theme.dart';

/// Ortak eksen yazısı: küçük, mürekkep-soluk (seri rengi değil).
TextStyle _axis(GezginPalette p) => TextStyle(
  fontSize: 11,
  color: p.inkSoft,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Okunaklı tik aralığı: 1, 2, 5 × 10ⁿ.
double _niceStep(double max, {int ticks = 4}) {
  if (max <= 0) return 1;
  final raw = max / ticks;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final n = raw / mag;
  return (n <= 1
          ? 1
          : n <= 2
          ? 2
          : n <= 5
          ? 5
          : 10) *
      mag;
}

/// Hafta/ay başına yürünen mesafe (tek seri → lejant yok, başlık adlandırır).
class DistanceBarChart extends StatelessWidget {
  const DistanceBarChart({
    super.key,
    required this.buckets,
    required this.label,
    required this.tooltipTitle,
  });

  final List<Bucket> buckets;

  /// Alt eksen yazısı (ör. "30 Kas", "Ağu").
  final String Function(DateTime) label;

  /// İpucunun ikinci satırı (ör. "30 Kas haftası").
  final String Function(DateTime) tooltipTitle;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    final km = [for (final b in buckets) b.distanceM / 1000];
    final maxKm = km.fold(0.0, math.max);
    final step = _niceStep(maxKm == 0 ? 1 : maxKm);
    final top = ((maxKm / step).ceil().clamp(1, 1 << 30)) * step;

    return Semantics(
      label:
          'Mesafe grafiği: ${[for (var i = 0; i < buckets.length; i++) '${label(buckets[i].start)} ${Fmt.distance(buckets[i].distanceM)}'].join(', ')}',
      child: BarChart(
        BarChartData(
          maxY: top,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          borderData: FlBorderData(
            show: true,
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: p.line.withValues(alpha: 0.6), strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 36,
                interval: step,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    v == 0 ? '0' : NumberFormat('0.#', 'tr').format(v),
                    style: _axis(p),
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(label(buckets[v.toInt()].start), style: _axis(p)),
                ),
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => p.ink,
              tooltipBorderRadius: BorderRadius.circular(8),
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItem: (group, _, _, _) {
                final b = buckets[group.x];
                return BarTooltipItem(
                  '${Fmt.distance(b.distanceM)} · ${b.trips} gezi\n',
                  TextStyle(color: p.paper, fontWeight: FontWeight.w600),
                  children: [
                    TextSpan(
                      text: tooltipTitle(b.start),
                      style: TextStyle(
                        color: p.paper.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w400,
                        fontSize: 12,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          barGroups: [
            for (var i = 0; i < km.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: km[i],
                    width: 18,
                    color: p.trail,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Mesafeye göre rakım çizgisi (tek seri, 2px çizgi, dokununca ipucu).
class ElevationChart extends StatelessWidget {
  const ElevationChart({super.key, required this.profile});

  final List<ElevationPoint> profile;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    final alts = profile.map((e) => e.altitudeM);
    final lo = alts.reduce(math.min), hi = alts.reduce(math.max);
    final step = _niceStep(math.max(hi - lo, 10), ticks: 3);
    final minY = (lo / step).floor() * step;
    final maxY = (hi / step).ceil() * step;
    final maxX = profile.last.distanceM / 1000;
    final xStep = _niceStep(maxX == 0 ? 1 : maxX, ticks: 4);

    return Semantics(
      label:
          'Yükseklik profili: en düşük ${lo.round()} m, en yüksek ${hi.round()} m',
      child: LineChart(
        LineChartData(
          minY: minY,
          maxY: maxY,
          minX: 0,
          maxX: maxX,
          borderData: FlBorderData(
            show: true,
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: p.line.withValues(alpha: 0.6), strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: step,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text('${v.round()} m', style: _axis(p)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: xStep,
                getTitlesWidget: (v, meta) {
                  // fl_chart uç değeri de yazar; ara değerse yanındakiyle
                  // çakışmasın diye gizle.
                  final off = (v / xStep - (v / xStep).round()).abs() > 1e-6;
                  if (v == meta.max && off) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      '${NumberFormat('0.#', 'tr').format(v)} km',
                      style: _axis(p),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            getTouchedSpotIndicator: (_, idx) => [
              for (final _ in idx)
                TouchedSpotIndicatorData(
                  FlLine(color: p.inkSoft, strokeWidth: 1),
                  FlDotData(
                    getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                      radius: 5,
                      color: p.trail,
                      strokeColor: p.panel,
                      strokeWidth: 2,
                    ),
                  ),
                ),
            ],
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => p.ink,
              tooltipBorderRadius: BorderRadius.circular(8),
              fitInsideHorizontally: true,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${s.y.round()} m · ${Fmt.distance(s.x * 1000)}',
                    TextStyle(color: p.paper, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (final e in profile)
                  FlSpot(e.distanceM / 1000, e.altitudeM),
              ],
              color: p.trail,
              barWidth: 2,
              isCurved: false,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: p.trail.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
