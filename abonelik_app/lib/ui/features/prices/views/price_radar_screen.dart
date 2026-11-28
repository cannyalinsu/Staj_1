import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/price_history.dart';
import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/monogram.dart';
import '../view_models/price_radar_view_model.dart';

/// Zam radarı: son 12 ayda zamlanan abonelikler, yüzde ve yıllık etki.
class PriceRadarScreen extends StatefulWidget {
  const PriceRadarScreen({super.key, required this.createViewModel});

  final PriceRadarViewModel Function() createViewModel;

  @override
  State<PriceRadarScreen> createState() => _PriceRadarScreenState();
}

class _PriceRadarScreenState extends State<PriceRadarScreen> {
  late final PriceRadarViewModel _vm = widget.createViewModel();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.priceRadar)),
      body: ListenableBuilder(
        listenable: _vm,
        builder: (context, _) {
          if (_vm.loading) return const SizedBox.shrink();
          final cost = _vm.yearlyCost.entries
              .map((e) => '+${formatMoneyShort(e.value, e.key, s.localeName)}')
              .join('  ');
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 24, 32),
            children: [
              if (_vm.increases.isEmpty)
                BrutalBox(child: Text(s.noPriceChanges, style: text.bodyLarge))
              else ...[
                BrutalBox(
                  color: p.stamp,
                  shadow: Brutal.heroShadow,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MonoLabel(
                        '${s.priceRadarHero} · ${s.last12Months}',
                        color: SubPalette.onStamp,
                        size: 11,
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          cost,
                          style: text.displayMedium?.copyWith(
                            color: SubPalette.onStamp,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.priceIncreasesCount(_vm.increases.length),
                        style: text.titleMedium?.copyWith(
                          color: SubPalette.onStamp,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                for (final t in _vm.increases)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _TrendRow(trend: t),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow({required this.trend});

  final PriceTrend trend;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final sub = trend.subscription;
    final locale = s.localeName;
    final since = DateFormat.yMMM(locale).format(trend.since);
    return BrutalBox(
      onTap: () => context.push(Routes.edit(sub.id!)),
      semanticLabel: sub.name,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Monogram(
            name: sub.name,
            colorIndex: sub.colorIndex,
            category: sub.category,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sub.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatMoney(trend.baseline, sub.currency, locale)}'
                  ' → ${formatMoney(trend.current, sub.currency, locale)}',
                  style: AppTheme.monoStyle(context, size: 12),
                ),
                Text(
                  s.upper(s.sinceDate(since)),
                  style: AppTheme.monoStyle(
                    context,
                    size: 10,
                    fontWeight: FontWeight.w400,
                    color: p.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                s.percent(trend.percent),
                style: text.titleLarge?.copyWith(color: p.stamp),
              ),
              Text(
                '+${formatMoneyShort(trend.extraPerYear, sub.currency, locale)}',
                style: AppTheme.monoStyle(context, size: 11, color: p.stamp),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
