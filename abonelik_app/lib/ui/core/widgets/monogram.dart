import 'package:material_ui/material_ui.dart';

import '../../../domain/models/subscription.dart';
import '../../../l10n/app_strings.dart';
import '../themes/app_theme.dart';
import 'category_icon.dart';

/// Aboneliğin renkli kare karosu: adın ilk harfi, ad boşsa kategori ikonu.
class Monogram extends StatelessWidget {
  const Monogram({
    super.key,
    required this.name,
    required this.colorIndex,
    required this.category,
    this.size = 48,
    this.faded = false,
  });

  final String name;
  final int colorIndex;
  final SubscriptionCategory category;
  final double size;

  /// İptal edilenlerde renk sönük gösterilir.
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final trimmed = name.trim();
    final letter = trimmed.isEmpty
        ? null
        : AppStrings.of(context)
              .upper(String.fromCharCode(trimmed.runes.first));
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: faded ? p.ground : p.tile(colorIndex),
          border: Border.all(color: p.edge, width: Brutal.border),
        ),
        child: letter == null
            ? Icon(
                categoryIcon(category),
                color: faded ? p.inkMuted : SubPalette.onColor,
                size: size * 0.5,
              )
            : Text(
                letter,
                style: AppTheme.weight(
                  TextStyle(
                    fontFamily: AppTheme.sans,
                    color: faded ? p.inkMuted : SubPalette.onColor,
                    fontSize: size * 0.5,
                    height: 1,
                  ),
                  FontWeight.w700,
                ),
              ),
      ),
    );
  }
}
