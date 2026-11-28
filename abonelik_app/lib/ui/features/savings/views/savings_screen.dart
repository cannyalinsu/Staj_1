import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/pro_status.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/top_bar.dart';
import '../view_models/savings_view_model.dart';

/// Tasarruf sekmesi: iptal edilen aboneliklerden "tasarruf fişi".
class SavingsScreen extends StatefulWidget {
  const SavingsScreen({super.key, required this.createViewModel});

  final SavingsViewModel Function() createViewModel;

  @override
  State<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends State<SavingsScreen> {
  late final SavingsViewModel _vm = widget.createViewModel();
  final _receiptKey = GlobalKey();

  /// Fişi PNG olarak paylaşır (Pro).
  Future<void> _share() async {
    if (!requirePro(context)) return;
    final boundary =
        _receiptKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ImageByteFormat.png);
    if (data == null) return;
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'subtrack-fis.png'));
    await file.writeAsBytes(data.buffer.asUint8List());
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: 'Subtrack'),
    );
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            if (_vm.loading) return const SizedBox.shrink();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 26, 32),
              children: [
                const TopBar(),
                const SizedBox(height: 24),
                Text(s.tabSavings, style: text.headlineSmall),
                const SizedBox(height: 20),
                if (_vm.summary.isEmpty)
                  const _Empty()
                else ...[
                  // Paylaşılan görsel bu kutunun içi: zeminiyle birlikte fiş.
                  RepaintBoundary(
                    key: _receiptKey,
                    child: Container(
                      color: SubPalette.of(context).ground,
                      padding: const EdgeInsets.fromLTRB(12, 16, 18, 22),
                      child: _Receipt(vm: _vm),
                    ),
                  ),
                  const SizedBox(height: 20),
                  BrutalButton(
                    label: s.share,
                    icon: Icons.ios_share_sharp,
                    onPressed: _share,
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

class _Receipt extends StatelessWidget {
  const _Receipt({required this.vm});

  final SavingsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final locale = s.localeName;
    final summary = vm.summary;
    final main = vm.mainCurrency;
    final dateFormat = DateFormat.yMd(locale);
    final shortDate = DateFormat.MMMd(locale);

    // Ana para birimi önce.
    final totals = summary.yearly.entries.toList()
      ..sort((a, b) {
        if (a.key == main) return -1;
        if (b.key == main) return 1;
        return a.key.compareTo(b.key);
      });
    final hero = totals.first;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        ReceiptPaper(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.receiptTitle,
                textAlign: TextAlign.center,
                style: AppTheme.monoStyle(context, size: 14),
              ),
              const SizedBox(height: 4),
              Text(
                s.receiptNo(summary.count, dateFormat.format(vm.today)),
                textAlign: TextAlign.center,
                style: AppTheme.monoStyle(
                  context,
                  size: 11,
                  fontWeight: FontWeight.w400,
                  color: p.inkMuted,
                ),
              ),
              const DashedLine(padding: EdgeInsets.fromLTRB(0, 14, 0, 6)),
              for (final sub in summary.cancelled)
                Semantics(
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => context.push(Routes.edit(sub.id!)),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LeaderRow(
                            left: sub.name,
                            right: formatMoneyShort(
                              sub.yearlyCostMinor,
                              sub.currency,
                              locale,
                            ),
                            bold: true,
                          ),
                          Text(
                            s.upper(
                              s.cancelledOn(shortDate.format(sub.cancelledAt!)),
                            ),
                            style: AppTheme.monoStyle(
                              context,
                              size: 11,
                              fontWeight: FontWeight.w400,
                              color: p.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const DashedLine(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: MonoLabel(s.yearlyGain, size: 13)),
                  Text(
                    formatMoneyShort(hero.value, hero.key, locale),
                    style: text.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontVariations: const [FontVariation.weight(700)],
                      letterSpacing: -1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              LeaderRow(
                left: s.upper(s.monthly),
                right: formatMoneyShort(hero.value / 12, hero.key, locale),
              ),
              for (final e in totals.skip(1))
                LeaderRow(
                  left: '',
                  right: '+${formatMoneyShort(e.value, e.key, locale)}',
                ),
              const DashedLine(padding: EdgeInsets.fromLTRB(0, 10, 0, 14)),
              const Barcode(),
              const SizedBox(height: 8),
              Text(
                s.upper(s.noBankNote),
                textAlign: TextAlign.center,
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
        // Damga barkodun üstüne basılır; tutarları kapatmaz.
        Positioned(bottom: 46, right: 18, child: Stamp(s.stampCancelled)),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReceiptPaper(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.receiptTitle,
                textAlign: TextAlign.center,
                style: AppTheme.monoStyle(context, size: 14),
              ),
              const DashedLine(padding: EdgeInsets.symmetric(vertical: 16)),
              Text(s.savingsEmptyTitle, style: text.titleLarge),
              const SizedBox(height: 8),
              Text(
                s.savingsEmptyBody,
                style: text.bodyMedium?.copyWith(color: p.inkMuted),
              ),
              const DashedLine(padding: EdgeInsets.symmetric(vertical: 16)),
              Opacity(opacity: 0.25, child: const Barcode()),
            ],
          ),
        ),
        const SizedBox(height: 28),
        BrutalButton(
          label: s.goToSubscriptions,
          icon: Icons.arrow_forward_sharp,
          color: p.paper,
          onPressed: () => context.go(Routes.subscriptions),
        ),
      ],
    );
  }
}
