import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/subscription.dart';
import '../../../../domain/models/usage_check.dart';
import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/themes/motion.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/monogram.dart';
import '../view_models/value_check_view_model.dart';

/// Aylık değer kontrolü: kart kart "bu ay kaç kez kullandın?" ve karar.
class ValueCheckScreen extends StatefulWidget {
  const ValueCheckScreen({super.key, required this.createViewModel});

  final ValueCheckViewModel Function() createViewModel;

  @override
  State<ValueCheckScreen> createState() => _ValueCheckScreenState();
}

class _ValueCheckScreenState extends State<ValueCheckScreen> {
  late final ValueCheckViewModel _vm = widget.createViewModel();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            if (_vm.loading) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(vm: _vm, strings: s),
                  const SizedBox(height: 16),
                  if (_vm.total > 0) ...[
                    _Progress(vm: _vm),
                    const SizedBox(height: 20),
                  ],
                  Expanded(
                    child: _vm.done ? _Summary(vm: _vm) : _Question(vm: _vm),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.vm, required this.strings});

  final ValueCheckViewModel vm;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final p = SubPalette.of(context);
    final month = DateFormat.MMMM(s.localeName).format(vm.month);
    return Row(
      children: [
        BrutalBox(
          padding: EdgeInsets.zero,
          shadow: 3,
          onTap: () => context.pop(),
          semanticLabel: s.close,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.arrow_back_sharp, color: p.ink),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MonoLabel('$month · ${s.valueCheck}', size: 11),
              Text(s.worthIt, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
        ),
        if (!vm.done)
          Text(
            '${vm.index + 1}/${vm.total}',
            style: AppTheme.monoStyle(context, size: 15),
          ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.vm});

  final ValueCheckViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return Row(
      children: [
        for (var i = 0; i < vm.total; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 10,
              decoration: BoxDecoration(
                color: i < vm.index
                    ? p.ink
                    : i == vm.index
                    ? p.accent
                    : p.paper,
                border: Border.all(color: p.edge, width: 2),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({required this.vm});

  final ValueCheckViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final sub = vm.current!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.reveal),
            switchInCurve: Motion.easeOut,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0.08, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: _Card(key: ValueKey(sub.id), vm: vm, subscription: sub),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            for (final (decision, color, icon) in [
              (UsageDecision.cancel, p.warn, Icons.close_sharp),
              (UsageDecision.later, p.paper, Icons.schedule_sharp),
              (UsageDecision.keep, p.accent, Icons.check_sharp),
            ]) ...[
              if (decision != UsageDecision.cancel) const SizedBox(width: 12),
              Expanded(
                child: BrutalButton(
                  label: s.decisionLabel(decision),
                  icon: icon,
                  color: color,
                  height: 60,
                  vertical: true,
                  onPressed: vm.canDecide ? () => vm.decide(decision) : null,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.vm, required this.subscription});

  final ValueCheckViewModel vm;
  final Subscription subscription;

  static const _labels = {
    UsageBucket.none: '0',
    UsageBucket.few: '1–3',
    UsageBucket.some: '4–10',
    UsageBucket.many: '10+',
  };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final sub = subscription;
    final locale = s.localeName;
    final perUse = vm.perUseMinor;
    final verdict = switch (vm.bucket) {
      null => s.verdictPrompt,
      UsageBucket.none => s.verdictUnused(
        formatMoney(sub.monthlyCostMinor, sub.currency, locale),
      ),
      _ => s.verdictPerUse(formatMoney(perUse!, sub.currency, locale)),
    };
    // Kart içeriği kadar yer kaplar; kısa ekranlarda kayar.
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        clipBehavior: Clip.none,
        child: Stack(
          children: [
            // Arkadaki iki eğik kart: sırada başkaları da var.
            Positioned.fill(
              child: Transform.rotate(
                angle: 0.04,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.paper,
                    border: Border.all(color: p.edge, width: Brutal.border),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Transform.rotate(
                angle: -0.025,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.paper,
                    border: Border.all(color: p.edge, width: Brutal.border),
                  ),
                ),
              ),
            ),
            BrutalBox(
              shadow: Brutal.heroShadow,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Monogram(
                        name: sub.name,
                        colorIndex: sub.colorIndex,
                        category: sub.category,
                        size: 60,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sub.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.headlineSmall,
                            ),
                            Text(
                              '${formatMoney(sub.amountMinor, sub.currency, locale)}'
                              ' · ${s.cycleLabel(sub.cycleUnit, sub.cycleCount)}',
                              style: AppTheme.monoStyle(context, size: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const DashedLine(padding: EdgeInsets.symmetric(vertical: 16)),
                  Text(s.usageQuestion(sub.category), style: text.titleLarge),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (final b in UsageBucket.values) ...[
                        if (b != UsageBucket.none) const SizedBox(width: 8),
                        Expanded(
                          child: _BucketChip(
                            label: _labels[b]!,
                            selected: vm.bucket == b,
                            onTap: () => vm.pick(b),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    color: p.ink,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Text(
                      verdict,
                      style: AppTheme.monoStyle(
                        context,
                        size: 13,
                        fontWeight: FontWeight.w400,
                        color: vm.bucket == UsageBucket.none
                            ? p.warn
                            : p.ground,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.upper(
                      s.perYear(
                        formatMoneyShort(
                          sub.yearlyCostMinor,
                          sub.currency,
                          locale,
                        ),
                      ),
                    ),
                    style: AppTheme.monoStyle(
                      context,
                      size: 11,
                      color: p.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BucketChip extends StatelessWidget {
  const _BucketChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.ink : p.paper,
            border: Border.all(color: p.edge, width: Brutal.border),
            boxShadow: selected
                ? null
                : [BoxShadow(color: p.edge, offset: const Offset(3, 3))],
          ),
          child: Text(
            label,
            style: AppTheme.monoStyle(
              context,
              size: 16,
              color: selected ? p.accent : p.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.vm});

  final ValueCheckViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final locale = s.localeName;
    final yearly = vm.cancelYearly.entries.toList();
    const ink = SubPalette.onColor;
    return ListView(
      clipBehavior: Clip.none,
      children: [
        BrutalBox(
          color: p.accent,
          shadow: Brutal.heroShadow,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MonoLabel(s.checkDone, color: ink),
              const SizedBox(height: 6),
              Text(
                s.couldSaveYearly,
                style: text.titleMedium?.copyWith(color: ink),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  yearly.isEmpty
                      ? formatMoneyShort(0, vm.currencyHint, locale)
                      : yearly
                            .map(
                              (e) => formatMoneyShort(e.value, e.key, locale),
                            )
                            .join(' + '),
                  style: text.displayMedium?.copyWith(color: ink),
                ),
              ),
            ],
          ),
        ),
        if (vm.decisions.isNotEmpty) ...[
          const SizedBox(height: 24),
          ReceiptPaper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (sub, decision) in vm.decisions)
                  LeaderRow(
                    left: sub.name,
                    right: s.upper(s.decisionShort(decision)),
                  ),
              ],
            ),
          ),
        ],
        if (vm.toCancel.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(s.checkDoneHint, style: text.bodyMedium),
          const SizedBox(height: 14),
          for (final sub in vm.toCancel)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: BrutalBox(
                color: p.warn,
                onTap: () => context.push(Routes.cancel(sub.id!)),
                semanticLabel: '${s.cancelNow}: ${sub.name}',
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        sub.name,
                        style: text.titleMedium?.copyWith(color: ink),
                      ),
                    ),
                    MonoLabel(s.cancelNow, color: ink),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_sharp, color: ink),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 24),
        BrutalButton(
          label: s.close,
          color: p.paper,
          onPressed: () => context.pop(),
        ),
      ],
    );
  }
}
