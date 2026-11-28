import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../routing/routes.dart';
import '../themes/app_theme.dart';
import 'brutal.dart';

/// Sekmelerin üst çubuğu: logo ve ayarlar düğmesi.
class TopBar extends StatelessWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return Row(
      children: [
        const Wordmark(),
        const Spacer(),
        BrutalBox(
          padding: EdgeInsets.zero,
          shadow: 3,
          onTap: () => context.push(Routes.settings),
          semanticLabel: AppStrings.of(context).settings,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.tune_sharp, color: p.ink),
          ),
        ),
      ],
    );
  }
}
