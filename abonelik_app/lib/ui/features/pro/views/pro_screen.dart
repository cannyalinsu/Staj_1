import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/entitlement_service.dart';
import '../../../../l10n/app_strings.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/pro_status.dart';
import '../../../core/widgets/brutal.dart';

/// Pro satın alma ekranı: özellikler, iki plan, geri yükleme.
class ProScreen extends StatefulWidget {
  const ProScreen({super.key, this.limitReached = false});

  /// Ücretsiz abonelik sınırına gelindiği için mi açıldı.
  final bool limitReached;

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  ProPlan _plan = ProPlan.yearly;

  @override
  void initState() {
    super.initState();
    context.read<ProStatus>().loadProducts();
  }

  Future<void> _buy() async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await context.read<ProStatus>().buy(_plan)) {
      messenger.showSnackBar(SnackBar(content: Text(s.storeUnavailable)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final status = context.watch<ProStatus>();
    const ink = SubPalette.onColor;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 24, 32),
        children: [
          BrutalBox(
            color: p.accent,
            shadow: Brutal.heroShadow,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Wordmark(size: 22),
                const SizedBox(height: 10),
                Text('PRO', style: text.displayMedium?.copyWith(color: ink)),
                const SizedBox(height: 8),
                Text(
                  status.isPro ? s.youArePro : s.proTagline,
                  style: text.titleMedium?.copyWith(color: ink),
                ),
              ],
            ),
          ),
          if (widget.limitReached && !status.isPro) ...[
            const SizedBox(height: 18),
            BrutalBox(
              color: p.warn,
              child: Text(
                s.freeLimitReached(ProStatus.freeLimit),
                style: text.titleSmall?.copyWith(color: ink),
              ),
            ),
          ],
          const SizedBox(height: 24),
          ReceiptPaper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final feature in s.proFeatures)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.check_sharp, color: p.ink, size: 20),
                        const SizedBox(width: 12),
                        Expanded(child: Text(feature, style: text.titleSmall)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (!status.isPro) ...[
            const SizedBox(height: 28),
            if (status.loadingProducts)
              const Center(child: CircularProgressIndicator())
            else if (status.products.isEmpty)
              Text(s.storeUnavailable, style: text.bodyMedium)
            else ...[
              for (final product in status.products)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _PlanTile(
                    product: product,
                    selected: _plan == product.plan,
                    onTap: () => setState(() => _plan = product.plan),
                  ),
                ),
              const SizedBox(height: 8),
              BrutalButton(
                label: s.buyPro,
                onPressed: status.busy ? null : _buy,
              ),
            ],
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                onPressed: status.busy ? null : status.restore,
                child: Text(s.restorePurchases),
              ),
            ),
            Text(
              s.subscriptionTerms,
              style: text.bodySmall?.copyWith(color: p.inkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.product,
    required this.selected,
    required this.onTap,
  });

  final ProProduct product;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final yearly = product.plan == ProPlan.yearly;
    final fg = selected ? p.ground : p.ink;
    return Semantics(
      selected: selected,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          BrutalBox(
            color: selected ? p.ink : p.paper,
            onTap: onTap,
            semanticLabel: yearly ? s.planYearly : s.planLifetime,
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_sharp
                      : Icons.radio_button_unchecked_sharp,
                  color: selected ? p.accent : p.ink,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        yearly ? s.planYearly : s.planLifetime,
                        style: text.titleMedium?.copyWith(color: fg),
                      ),
                      Text(
                        yearly
                            ? s.yearlyPrice(product.price)
                            : s.lifetimePrice(product.price),
                        style: AppTheme.monoStyle(context, size: 13, color: fg),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (yearly)
            Positioned(
              top: -12,
              right: 16,
              child: Stamp(s.recommended, size: 12),
            ),
        ],
      ),
    );
  }
}
