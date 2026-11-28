import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/monogram.dart';
import '../../../core/view_models/pro_status.dart';
import '../../../core/widgets/top_bar.dart';
import '../view_models/subscriptions_view_model.dart';

/// Abonelikler sekmesi: aktifler en pahalıdan ucuza, altta iptal edilenler.
class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({super.key, required this.createViewModel});

  final SubscriptionsViewModel Function() createViewModel;

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  late final SubscriptionsViewModel _vm = widget.createViewModel();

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
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            if (_vm.loading) return const SizedBox.shrink();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 24, 32),
              children: [
                const TopBar(),
                const SizedBox(height: 24),
                Text(s.tabSubscriptions, style: text.headlineSmall),
                const SizedBox(height: 16),
                BrutalButton(
                  label: s.addSubscription,
                  icon: Icons.add_sharp,
                  onPressed: () => context.push(
                    context.read<ProStatus>().canAdd(_vm.active.length)
                        ? Routes.newSubscription
                        : '${Routes.pro}?reason=limit',
                  ),
                ),
                if (_vm.active.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: MonoLabel(
                          '${s.activeSection} · ${_vm.active.length}',
                        ),
                      ),
                      MonoLabel(s.sortedByCost, color: p.inkMuted, size: 11),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final sub in _vm.active)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _SubscriptionCard(
                        subscription: sub,
                        trailing: sub.isInstallment
                            ? s.installmentProgress(
                                _vm.paidInstallments(sub),
                                sub.installments!,
                              )
                            : DateFormat.MMMd(s.localeName)
                                  .format(_vm.nextPayment(sub)),
                        unused: _vm.isUnused(sub),
                      ),
                    ),
                ],
                if (_vm.ended.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  MonoLabel('${s.endedSection} · ${_vm.ended.length}'),
                  const SizedBox(height: 12),
                  for (final sub in _vm.ended)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _SubscriptionCard(
                        subscription: sub,
                        trailing: s.ended,
                      ),
                    ),
                ],
                if (_vm.cancelled.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  MonoLabel('${s.cancelledSection} · ${_vm.cancelled.length}'),
                  const SizedBox(height: 12),
                  for (final sub in _vm.cancelled)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _SubscriptionCard(
                        subscription: sub,
                        trailing: s.cancelledOn(
                          DateFormat.MMMd(s.localeName)
                              .format(sub.cancelledAt!),
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.subscription,
    required this.trailing,
    this.unused = false,
  });

  /// Son değer kontrolünde hiç kullanılmadı denmiş: turuncu etiket.
  final bool unused;

  final Subscription subscription;

  /// Sağ alttaki küçük satır: sonraki ödeme ya da iptal tarihi.
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final sub = subscription;
    final cancelled = !sub.isActive;
    return BrutalBox(
      color: cancelled ? p.ground : p.paper,
      shadow: cancelled ? 2 : Brutal.shadow,
      padding: const EdgeInsets.all(12),
      onTap: () => context.push(Routes.edit(sub.id!)),
      semanticLabel: sub.name,
      child: Row(
        children: [
          Monogram(
            name: sub.name,
            colorIndex: sub.colorIndex,
            category: sub.category,
            faded: cancelled,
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
                  style: text.titleMedium?.copyWith(
                    color: cancelled ? p.inkMuted : p.ink,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                    decorationThickness: 2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${s.cycleLabel(sub.cycleUnit, sub.cycleCount)}'
                  ' · ${s.categoryName(sub.category)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: p.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${sub.isVariable ? '≈' : ''}'
                '${formatMoney(sub.amountMinor, sub.currency, s.localeName)}',
                style: AppTheme.monoStyle(
                  context,
                  size: 15,
                  color: cancelled ? p.inkMuted : p.ink,
                ),
              ),
              const SizedBox(height: 4),
              if (unused)
                Container(
                  color: p.warn,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    s.upper(s.unusedBadge),
                    style: AppTheme.monoStyle(
                      context,
                      size: 10,
                      color: SubPalette.onColor,
                    ),
                  ),
                )
              else
                Text(
                  s.upper(trailing),
                  style: AppTheme.monoStyle(
                    context,
                    size: 11,
                    color: cancelled ? p.stamp : p.inkMuted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
