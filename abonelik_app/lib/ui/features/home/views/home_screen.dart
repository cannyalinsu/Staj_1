import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/monogram.dart';
import '../../../core/widgets/month_strip.dart';
import '../view_models/home_view_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.createViewModel});

  final HomeViewModel Function() createViewModel;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeViewModel _vm = widget.createViewModel();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final showFab = !_vm.loading && !_vm.isEmpty;
        return Scaffold(
          appBar: AppBar(
            title: const _Wordmark(),
            actions: [
              IconButton(
                tooltip: s.settings,
                icon: const Icon(Icons.tune),
                onPressed: () => context.push(Routes.settings),
              ),
              const SizedBox(width: 4),
            ],
          ),
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  onPressed: () => context.push(Routes.newSubscription),
                  icon: const Icon(Icons.add),
                  label: Text(s.addSubscription),
                )
              : null,
          body: _vm.loading
              ? const SizedBox.shrink()
              : _vm.isEmpty
              ? _EmptyState(onAdd: () => context.push(Routes.newSubscription))
              : _Content(vm: _vm),
        );
      },
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    final palette = SubPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: palette.accent,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        const Text('Subtrack'),
      ],
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final children = <Widget>[_Summary(vm: vm), const SizedBox(height: 28)];
    UpcomingSection? current;
    for (final p in vm.upcoming) {
      final section = vm.sectionOf(p);
      if (section != current) {
        current = section;
        children.add(
          _SectionHeader(switch (section) {
            UpcomingSection.thisWeek => s.thisWeek,
            UpcomingSection.thisMonth => s.laterThisMonth,
            UpcomingSection.later => s.later,
          }),
        );
      }
      children.add(_PaymentRow(payment: p));
    }
    return ListView(
      // FAB son satırın üstünü kapatmasın.
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 112),
      children: children,
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final palette = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final locale = s.localeName;
    final currency = vm.mainCurrency;
    final month = DateFormat.MMMM(locale).format(vm.today);
    final others = vm.otherMonthTotals;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.upper('${s.thisMonth} · $month'), style: text.labelMedium),
        const SizedBox(height: 6),
        Text(
          formatMoney(vm.monthTotalMain, currency, locale),
          style: text.displaySmall?.copyWith(color: palette.ink),
        ),
        const SizedBox(height: 8),
        Text(
          '${s.remaining(formatMoney(vm.remainingMain, currency, locale))}'
          '  ·  '
          '${s.perYear(formatMoneyShort(vm.yearlyMain, currency, locale))}',
          style: AppTheme.amount(text.bodyMedium)
              .copyWith(color: palette.inkMuted),
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in others.entries)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '+ ${formatMoney(e.value, e.key, locale)}',
                    style: AppTheme.amount(text.labelLarge)
                        .copyWith(color: palette.ink),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        MonthStrip(days: vm.days, today: vm.today.day),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              '1',
              style: text.labelSmall?.copyWith(color: palette.inkMuted),
            ),
            const Spacer(),
            Text(
              '${vm.days.length}',
              style: text.labelSmall?.copyWith(color: palette.inkMuted),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Text(
        AppStrings.of(context).upper(label),
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});

  final UpcomingPayment payment;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final palette = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final sub = payment.subscription;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(Routes.edit(sub.id!)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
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
                        '${s.cycleLabel(sub.cycleUnit, sub.cycleCount)}'
                        ' · ${s.categoryName(sub.category)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: palette.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatMoney(sub.amountMinor, sub.currency, s.localeName),
                      style: AppTheme.amount(text.titleMedium),
                    ),
                    const SizedBox(height: 4),
                    _DuePill(payment: payment),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kalan gün etiketi: bugün/yarın limon dolgu, 3 güne kadar limon yazı,
/// sonrası tarih.
class _DuePill extends StatelessWidget {
  const _DuePill({required this.payment});

  final UpcomingPayment payment;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final palette = SubPalette.of(context);
    final style = Theme.of(context).textTheme.labelMedium;
    final days = payment.daysLeft;
    if (days <= 1) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: palette.accent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          days == 0 ? s.today : s.tomorrow,
          style: style?.copyWith(color: palette.onAccent),
        ),
      );
    }
    if (days <= 3) {
      return Text(
        s.inDays(days),
        style: style?.copyWith(color: palette.accentInk),
      );
    }
    return Text(
      DateFormat.MMMd(s.localeName).format(payment.date),
      style: style,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final palette = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Boş ayın şeridi: hepsi sönük, bir tanesi limon.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 14; i++)
                Container(
                  width: 6,
                  height: i == 9 ? 40 : 12,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: i == 9 ? palette.accent : palette.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 28),
          Text(s.emptyTitle, style: text.headlineSmall),
          const SizedBox(height: 10),
          Text(
            s.emptyBody,
            style: text.bodyLarge?.copyWith(color: palette.inkMuted),
          ),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(s.addSubscription),
          ),
        ],
      ),
    );
  }
}
