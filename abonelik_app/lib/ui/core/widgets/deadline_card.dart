import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/subscription.dart';
import '../../../l10n/app_strings.dart';
import '../themes/app_theme.dart';
import 'brutal.dart';

/// Turuncu "son iptal günü" kartı: solda kalan gün sayacı.
class DeadlineCard extends StatelessWidget {
  const DeadlineCard({
    super.key,
    required this.subscription,
    required this.deadline,
    required this.today,
    this.onTap,
  });

  final Subscription subscription;
  final CancelDeadline deadline;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    const ink = SubPalette.onColor;
    final days = deadline.daysLeft(today);
    final date = DateFormat.MMMMd(s.localeName).format(deadline.endsOn);
    final isTrial = deadline.kind == DeadlineKind.trial;
    final detail = isTrial
        ? s.trialChargesOn(date)
        : subscription.renewMonths == null
        ? s.contractEndsOn(date)
        : s.contractRenewsOn(date);
    return BrutalBox(
      color: SubPalette.of(context).warn,
      onTap: onTap,
      semanticLabel:
          '${isTrial ? s.alertTrial : s.alertContract}: ${subscription.name}',
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            color: ink,
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$days',
                  style: text.titleLarge?.copyWith(
                    color: SubPalette.of(context).accent,
                  ),
                ),
                Text(
                  s.upper(s.daysShort),
                  style: AppTheme.monoStyle(
                    context,
                    size: 9,
                    color: SubPalette.of(context).accent,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MonoLabel(
                  isTrial ? s.alertTrial : s.alertContract,
                  size: 11,
                  color: ink,
                ),
                const SizedBox(height: 2),
                Text(
                  subscription.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(color: ink),
                ),
                Text(detail, style: text.bodySmall?.copyWith(color: ink)),
              ],
            ),
          ),
          if (onTap != null) const Icon(Icons.arrow_forward_sharp, color: ink),
        ],
      ),
    );
  }
}
