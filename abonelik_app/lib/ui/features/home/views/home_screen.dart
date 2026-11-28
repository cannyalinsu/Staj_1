import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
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
                    left: p.subscription.name,
                    right: formatMoney(
                      p.subscription.amountMinor,
                      p.subscription.currency,
                      locale,
                    ),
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
