import 'package:material_ui/material_ui.dart';

import '../themes/app_theme.dart';

/// Alt kenarı kalın, basınca çöken hap buton.
class PillButton extends StatefulWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.edge,
    this.foreground,
    this.outlined = false,
    this.height = 58,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final Color? edge;
  final Color? foreground;
  final bool outlined;
  final double height;

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onPressed != null && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    final enabled = widget.onPressed != null;
    final depth = widget.outlined ? 3.0 : 5.0;
    final face = !enabled
        ? p.line
        : widget.outlined
        ? p.bg
        : widget.color ?? p.button;
    final edge = !enabled
        ? p.line
        : widget.outlined
        ? p.line
        : widget.edge ?? Color.lerp(face, Colors.black, 0.45)!;
    final fg = !enabled
        ? p.inkSoft
        : widget.outlined
        ? p.ink
        : widget.foreground ?? p.onButton;
    final shape = StadiumBorder(
      side: widget.outlined ? BorderSide(color: p.line, width: 2) : BorderSide.none,
    );
    final offset = _down || !enabled ? depth - 1 : 0.0;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onPressed,
        child: SizedBox(
          height: widget.height + depth,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: widget.height,
                child: DecoratedBox(decoration: ShapeDecoration(color: edge, shape: const StadiumBorder())),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 70),
                left: 0,
                right: 0,
                top: offset,
                height: widget.height,
                child: DecoratedBox(
                  decoration: ShapeDecoration(color: face, shape: shape),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, size: 22, color: fg),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.label.copyWith(fontSize: 18, color: fg),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Çerçeveli, alt kenarı kalın küçük blok (seçim ve öneri için).
class BlockChip extends StatelessWidget {
  const BlockChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    final color = selected ? p.accent : p.line;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? Color.lerp(p.bg, p.accent, 0.08) : p.bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: color, width: 2),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: color, width: 3)),
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: selected ? p.accent : p.inkSoft),
                  const SizedBox(width: 6),
                ],
                Text(label, style: AppText.label.copyWith(color: selected ? p.accent : p.ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// İnce çerçeveli içerik kartı.
class FrameCard extends StatelessWidget {
  const FrameCard({super.key, required this.child, this.header});
  final Widget child;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) ...[
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 12, 12), child: header),
            Divider(height: 2, thickness: 2, color: p.line),
          ],
          child,
        ],
      ),
    );
  }
}
