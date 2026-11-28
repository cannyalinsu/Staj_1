import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/pro_status.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/deadline_card.dart';
import '../../../core/widgets/top_bar.dart';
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
                if (_vm.isEmpty)
                  const _EmptyHero()
                else ...[
                  _Hero(vm: _vm),
                  const SizedBox(height: 20),
                  _Stats(vm: _vm),
                  const SizedBox(height: 24),
                  for (final (sub, deadline) in _vm.alerts) ...[
                    DeadlineCard(
                      subscription: sub,
                      deadline: deadline,
                      today: _vm.today,
                      onTap: () => context.push(Routes.cancel(sub.id!)),
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (_vm.alerts.isNotEmpty) const SizedBox(height: 6),
                  if (_vm.increases.isNotEmpty) ...[
                    _PriceRadarCard(vm: _vm),
                    const SizedBox(height: 24),
                  ],
                  if (_vm.pendingChecks > 0) ...[
                    _ValueCheckCard(
                      pending: _vm.pendingChecks,
                      month: _vm.today,
                    ),
                    const SizedBox(height: 24),
                  ],
                  _UpcomingReceipt(vm: _vm),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final locale = s.localeName;
    final savings = vm.savings;
    final currency = savings.isEmpty ? vm.mainCurrency : vm.savingsCurrency;
    final hasSavings = !savings.isEmpty;
    final ink = SubPalette.onColor;

    final String label;
    final String amount;
    final String caption;
    if (hasSavings) {
      label = s.yearlySavings;
      amount = formatMoneyShort(savings.yearlyIn(currency), currency, locale);
      final others = savings
          .othersThan(currency)
          .entries
          .map((e) => '+${formatMoneyShort(e.value, e.key, locale)}');
      caption = [s.cancelledCount(savings.count), ...others].join(' · ');
    } else {
      label = s.dueThisMonth;
      amount = formatMoney(vm.monthTotalMain, currency, locale);
      caption = s.firstSavingHint;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        BrutalBox(
          color: p.accent,
          shadow: Brutal.heroShadow,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MonoLabel(label, color: ink),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    amount,
                    style: text.displayMedium?.copyWith(color: ink),
                  ),
                ),
                const SizedBox(height: 10),
                Text(caption, style: text.bodyMedium?.copyWith(color: ink)),
              ],
            ),
          ),
        ),
        if (hasSavings)
          Positioned(
            top: -12,
            right: 14,
            child: Transform.rotate(
              angle: 0.07,
              child: Container(
                color: p.ink,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  s.upper(
                    s.perMonthPlus(
                      formatMoneyShort(
                        savings.monthlyIn(currency),
                        currency,
                        locale,
                      ),
                    ),
                  ),
                  style: AppTheme.monoStyle(context, color: p.ground),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final locale = s.localeName;
    final currency = vm.mainCurrency;
    final hasSavings = !vm.savings.isEmpty;
    final cards = hasSavings
        ? [
            (
              s.dueThisMonth,
              formatMoneyShort(vm.monthTotalMain, currency, locale),
            ),
            (
              s.leftThisMonth,
              formatMoneyShort(vm.remainingMain, currency, locale),
            ),
          ]
        : [
            (
              s.leftThisMonth,
              formatMoneyShort(vm.remainingMain, currency, locale),
            ),
            (s.yearlyCost, formatMoneyShort(vm.yearlyMain, currency, locale)),
          ];
    final others = vm.otherMonthTotals;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(
                child: _StatCard(label: cards[i].$1, value: cards[i].$2),
              ),
            ],
          ],
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            others.entries
                .map((e) => '+ ${formatMoney(e.value, e.key, locale)}')
                .join('   '),
            style: AppTheme.monoStyle(context, size: 13),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return BrutalBox(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonoLabel(label, size: 11, color: p.inkMuted),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingReceipt extends StatelessWidget {
  const _UpcomingReceipt({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final locale = s.localeName;
    final dayFormat = DateFormat('dd MMM', locale);
    String dateLabel(UpcomingPayment p) => s.upper(switch (p.daysLeft) {
      0 => s.today,
      1 => s.tomorrow,
      _ => dayFormat.format(p.date).replaceAll('.', ''),
    });

    // Ana para birimi toplamı önce.
    final totals = vm.upcomingTotals.entries.toList()
      ..sort((a, b) {
        if (a.key == vm.mainCurrency) return -1;
        if (b.key == vm.mainCurrency) return 1;
        return a.key.compareTo(b.key);
      });

    return ReceiptPaper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: MonoLabel(s.upcomingPayments)),
              MonoLabel(s.nextDays(HomeViewModel.upcomingDays)),
            ],
          ),
          const DashedLine(),
          if (vm.upcoming.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                s.noUpcoming,
                style: AppTheme.monoStyle(context, fontWeight: FontWeight.w400),
              ),
            )
          else
            for (final p in vm.upcoming)
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.push(Routes.edit(p.subscription.id!)),
                  child: LeaderRow(
                    leading: dateLabel(p),
                    left: _receiptName(p),
                    right:
                        '${p.subscription.isVariable ? '≈' : ''}'
                        '${formatMoney(p.subscription.amountMinor, p.subscription.currency, locale)}',
                  ),
                ),
              ),
          const DashedLine(),
          for (final (i, e) in totals.indexed)
            LeaderRow(
              left: i == 0 ? s.upper(s.total) : '',
              right: formatMoney(e.value, e.key, locale),
              bold: true,
            ),
        ],
      ),
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final ink = SubPalette.onColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BrutalBox(
          color: p.accent,
          shadow: Brutal.heroShadow,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.emptyTitle,
                style: text.headlineSmall?.copyWith(color: ink),
              ),
              const SizedBox(height: 10),
              Text(s.emptyBody, style: text.bodyLarge?.copyWith(color: ink)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        BrutalButton(
          label: s.addSubscription,
          icon: Icons.add_sharp,
          color: p.paper,
          onPressed: () => context.push(Routes.newSubscription),
        ),
      ],
    );
  }
}

/// Siyah "değer kontrolü" kartı: bu ay kararı bekleyen abonelikler.
class _ValueCheckCard extends StatelessWidget {
  const _ValueCheckCard({required this.pending, required this.month});

  final int pending;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final monthName = DateFormat.MMMM(s.localeName).format(month);
    // Koyu temada kart açık renk olur; yazı ve çubuklar zemin rengine döner.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? p.ground : p.paper;
    final signal = dark ? p.ground : p.accent;
    return BrutalBox(
      color: p.ink,
      shadowColor: p.accent,
      onTap: () => context.push(Routes.valueCheck),
      semanticLabel: '${s.valueCheck}: ${s.pendingDecisions(pending)}',
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            Container(
              width: 10,
              height: 36,
              decoration: BoxDecoration(
                color: i < 2 ? signal : null,
                border: Border.all(color: signal, width: 2),
              ),
            ),
            const SizedBox(width: 4),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MonoLabel(
                  '$monthName · ${s.valueCheck}',
                  size: 11,
                  color: signal,
                ),
                const SizedBox(height: 2),
                Text(
                  s.pendingDecisions(pending),
                  style: text.titleMedium?.copyWith(color: fg),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${s.start} →',
            style: text.titleMedium?.copyWith(color: signal),
          ),
        ],
      ),
    );
  }
}

/// Zam radarı kartı: son 12 ayda zamlanan abonelikler ve yıllık etkisi.
class _PriceRadarCard extends StatelessWidget {
  const _PriceRadarCard({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final cost = vm.increaseCost.entries
        .map((e) => formatMoneyShort(e.value, e.key, s.localeName))
        .join(' + ');
    final top = vm.increases.first;
    return BrutalBox(
      onTap: () {
        if (requirePro(context)) context.push(Routes.prices);
      },
      semanticLabel:
          '${s.priceRadar}: ${s.priceIncreasesCount(vm.increases.length)}',
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            color: p.stamp,
            alignment: Alignment.center,
            child: Text(
              s.percent(top.percent),
              style: AppTheme.monoStyle(
                context,
                size: 13,
                color: SubPalette.onStamp,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MonoLabel(
                  '${s.priceRadar} · ${s.last12Months}',
                  size: 11,
                  color: p.inkMuted,
                ),
                const SizedBox(height: 2),
                Text(
                  s.priceIncreasesCount(vm.increases.length),
                  style: text.titleMedium,
                ),
                Text(
                  s.extraPerYear(cost),
                  style: AppTheme.monoStyle(context, size: 12, color: p.stamp),
                ),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_sharp, color: p.ink),
        ],
      ),
    );
  }
}

/// Fiş satırındaki ad; taksitlerde kaçıncı taksit olduğu da yazılır.
String _receiptName(UpcomingPayment p) {
  final s = p.subscription;
  final total = s.installments;
  if (total == null) return s.name;
  return '${s.name} ${s.paidInstallments(p.date) + 1}/$total';
}
