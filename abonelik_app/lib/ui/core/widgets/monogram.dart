import 'package:material_ui/material_ui.dart';

import '../../../domain/models/subscription.dart';
import '../../../l10n/app_strings.dart';
import '../themes/app_theme.dart';
import 'category_icon.dart';

/// Aboneliğin renkli karosu: adın ilk harfi, ad boşsa kategori ikonu.
class Monogram extends StatelessWidget {
  const Monogram({
    super.key,
    required this.name,
    required this.colorIndex,
    required this.category,
    this.size = 44,
  });

  final String name;
  final int colorIndex;
  final SubscriptionCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = SubPalette.of(context).tile(colorIndex);
    final onColor = SubPalette.onTile(color);
    final trimmed = name.trim();
    final letter = trimmed.isEmpty
        ? null
        : AppStrings.of(context)
              .upper(String.fromCharCode(trimmed.runes.first));
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: letter == null
          ? Icon(categoryIcon(category), color: onColor, size: size * 0.5)
          : Text(
              letter,
              style: TextStyle(
                color: onColor,
                fontSize: size * 0.45,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
    );
  }
}
