import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../transfer/views/transfer_hub.dart';
import 'keyboard_page.dart';
import 'control_hub.dart';
import 'touchpad_page.dart';

/// Bağlıyken: durum, aktarım (pano ve dosya), klavye, kumanda (sunum, medya) ve touchpad arasında gezinme. Alt menü
/// WHOOP'taki gibi yüzen bir hap; touchpad ayrı, parlayan yuvarlak buton.
class ControlShell extends StatefulWidget {
  const ControlShell({
    super.key,
    required this.dashboard,
    this.keyboardOpen = false,
  });

  final Widget dashboard;

  /// Telefon klavyesi açıkken menü yazı alanını kapatmasın diye gizlenir.
  /// Scaffold gövdeden klavye boşluğunu çıkardığı için dışarıdan gelir.
  final bool keyboardOpen;

  @override
  State<ControlShell> createState() => _ControlShellState();
}

class _ControlShellState extends State<ControlShell> {
  var _index = 0;

  static const _touchpad = 4;

  @override
  Widget build(BuildContext context) {
    final pages = [
      widget.dashboard,
      const TransferHub(),
      const KeyboardPage(),
      const ControlHub(),
      const TouchpadPage(),
    ];
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(key: ValueKey(_index), child: pages[_index]),
          ),
        ),
        if (!widget.keyboardOpen)
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: _NavBar(
              index: _index,
              onSelect: (i) => setState(() => _index = i),
              touchpadIndex: _touchpad,
            ),
          ),
      ],
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.index,
    required this.onSelect,
    required this.touchpadIndex,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final int touchpadIndex;

  static const _items = [
    (Icons.monitor_heart_outlined, 'Durum'),
    (Icons.swap_vert_rounded, 'Aktar'),
    (Icons.keyboard_outlined, 'Klavye'),
    (Icons.tune_rounded, 'Kumanda'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 76,
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: p.stroke)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  p.panelHigh.withValues(alpha: 0.96),
                  p.panel.withValues(alpha: 0.96),
                ],
              ),
              shadows: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: _NavItem(
                      icon: _items[i].$1,
                      label: _items[i].$2,
                      selected: index == i,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        _GlowButton(
          selected: index == touchpadIndex,
          onTap: () => onSelect(touchpadIndex),
        ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final c = selected ? p.text : p.faint;
    return InkResponse(
      onTap: onTap,
      radius: 40,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: c, size: 26),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: c,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// İndigo halkalı, parlayan touchpad butonu.
class _GlowButton extends StatelessWidget {
  const _GlowButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.panelHigh,
          border: Border.all(color: p.stroke),
          boxShadow: [
            BoxShadow(
              color: p.indigo.withValues(alpha: selected ? 0.55 : 0.22),
              blurRadius: selected ? 26 : 16,
            ),
          ],
        ),
        padding: const EdgeInsets.all(12),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? p.indigo : p.indigo.withValues(alpha: 0.7),
              width: 2.4,
            ),
          ),
          child: Icon(Icons.mouse_outlined, color: p.text, size: 24),
        ),
      ),
    );
  }
}
