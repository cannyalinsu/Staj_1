import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../core/themes/app_theme.dart';

/// Üç sekmeli iskelet: Özet / Abonelikler / Tasarruf. Alt menü brütalist:
/// kalın üst çizgi, seçili sekme limon.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final tabs = [
      (Icons.grid_view_sharp, s.tabOverview),
      (Icons.format_list_bulleted_sharp, s.tabSubscriptions),
      (Icons.receipt_long_sharp, s.tabSavings),
    ];
    return Scaffold(
      body: shell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: p.paper,
          border: Border(top: BorderSide(color: p.edge, width: 3)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: _Tab(
                      icon: tabs[i].$1,
                      label: tabs[i].$2,
                      selected: shell.currentIndex == i,
                      divider: i < tabs.length - 1,
                      onTap: () => shell.goBranch(
                        i,
                        initialLocation: i == shell.currentIndex,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.divider,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final fg = selected ? SubPalette.onColor : p.ink;
    final text = Theme.of(context).textTheme.labelMedium;
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: selected ? p.accent : null,
            border: divider
                ? Border(
                    right: BorderSide(color: p.edge, width: Brutal.border),
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: fg, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.weight(
                  text!.copyWith(color: fg),
                  selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
