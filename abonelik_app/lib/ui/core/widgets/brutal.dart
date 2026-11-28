import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../themes/app_theme.dart';
import '../themes/motion.dart';

/// Kalın çerçeveli, sert gölgeli kutu. [onTap] verilirse basınca gölgesine
/// "oturur" (dokunsal his).
class BrutalBox extends StatefulWidget {
  const BrutalBox({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(14),
    this.shadow = Brutal.shadow,
    this.shadowColor,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;

  /// Dolgu rengi; verilmezse kağıt rengi.
  final Color? color;
  final EdgeInsetsGeometry padding;
  final double shadow;
  final Color? shadowColor;
  final VoidCallback? onTap;

  /// Dokunulabilir kutular için ekran okuyucu etiketi.
  final String? semanticLabel;

  @override
  State<BrutalBox> createState() => _BrutalBoxState();
}

class _BrutalBoxState extends State<BrutalBox> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final offset = _pressed ? 0.0 : widget.shadow;
    final box = AnimatedContainer(
      duration: Motion.of(context, const Duration(milliseconds: 70)),
      curve: Motion.easeOut,
      transform: Matrix4.translationValues(
        widget.shadow - offset,
        widget.shadow - offset,
        0,
      ),
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.color ?? p.paper,
        border: Border.all(color: p.edge, width: Brutal.border),
        boxShadow: offset == 0
            ? const []
            : [
                BoxShadow(
                  color: widget.shadowColor ?? p.edge,
                  offset: Offset(offset, offset),
                ),
              ],
      ),
      child: widget.child,
    );
    final onTap = widget.onTap;
    if (onTap == null) return box;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

/// Büyük brütalist düğme.
class BrutalButton extends StatelessWidget {
  const BrutalButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.height = 56,
    this.vertical = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Dar düğmelerde ikon yazının üstünde.
  final bool vertical;

  /// Dolgu; verilmezse limon.
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final enabled = onPressed != null;
    final fill = color ?? p.accent;
    // Renkli dolguda yazı hep koyu; kağıt dolguda temanın yazı rengi.
    final fg = fill == p.paper ? p.ink : SubPalette.onColor;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: BrutalBox(
        color: fill,
        padding: EdgeInsets.zero,
        onTap: onPressed,
        semanticLabel: label,
        child: SizedBox(
          height: height,
          child: Flex(
            direction: vertical ? Axis.vertical : Axis.horizontal,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, color: fg, size: 20),
                SizedBox(width: vertical ? 0 : 8, height: vertical ? 2 : 0),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (vertical
                              ? Theme.of(context).textTheme.labelLarge
                              : Theme.of(context).textTheme.titleMedium)
                          ?.copyWith(color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Küçük, kalın, büyük harfli etiket (JetBrains Mono).
class MonoLabel extends StatelessWidget {
  const MonoLabel(this.text, {super.key, this.color, this.size = 12});

  final String text;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      AppStrings.of(context).upper(text),
      style: AppTheme.monoStyle(context, size: size, color: color),
    );
  }
}

/// Fiş kağıdı: tırtıklı üst/alt kenar ve sert gölge.
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({
    super.key,
    required this.child,
    this.topTeeth = true,
    this.padding = const EdgeInsets.fromLTRB(18, 18, 18, 18),
  });

  final Widget child;
  final bool topTeeth;
  final EdgeInsets padding;

  static const _tooth = 6.0;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return CustomPaint(
      painter: _ReceiptPainter(
        paper: p.paper,
        shadow: p.edge,
        topTeeth: topTeeth,
      ),
      child: Padding(
        padding: padding.add(
          EdgeInsets.only(top: topTeeth ? _tooth : 0, bottom: _tooth),
        ),
        child: child,
      ),
    );
  }
}

class _ReceiptPainter extends CustomPainter {
  _ReceiptPainter({
    required this.paper,
    required this.shadow,
    required this.topTeeth,
  });

  final Color paper;
  final Color shadow;
  final bool topTeeth;

  Path _path(Size size) {
    const t = ReceiptPaper._tooth;
    final count = math.max(1, (size.width / (t * 2)).round());
    final step = size.width / count;
    final path = Path()..moveTo(0, topTeeth ? t : 0);
    if (topTeeth) {
      for (var i = 0; i < count; i++) {
        path
          ..lineTo(step * i + step / 2, 0)
          ..lineTo(step * (i + 1), t);
      }
    } else {
      path.lineTo(size.width, 0);
    }
    path.lineTo(size.width, size.height - t);
    for (var i = count; i > 0; i--) {
      path
        ..lineTo(step * i - step / 2, size.height)
        ..lineTo(step * (i - 1), size.height - t);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _path(size);
    canvas.drawPath(
      path.shift(const Offset(Brutal.heroShadow, Brutal.heroShadow)),
      Paint()..color = shadow,
    );
    canvas.drawPath(path, Paint()..color = paper);
  }

  @override
  bool shouldRepaint(_ReceiptPainter old) =>
      old.paper != paper || old.shadow != shadow || old.topTeeth != topTeeth;
}

/// Fişteki kesik çizgi.
class DashedLine extends StatelessWidget {
  const DashedLine({
    super.key,
    this.padding = const EdgeInsets.symmetric(vertical: 10),
  });

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: CustomPaint(
        size: const Size(double.infinity, 2),
        painter: _DashPainter(SubPalette.of(context).ink, dash: 6, gap: 4),
      ),
    );
  }
}

/// "Netflix ........ ₺229,99" gibi noktalı satır.
class LeaderRow extends StatelessWidget {
  const LeaderRow({
    super.key,
    required this.left,
    required this.right,
    this.leading,
    this.bold = false,
  });

  final String left;
  final String right;

  /// Soldaki sabit genişlikli sütun (ör. tarih).
  final String? leading;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final base = AppTheme.monoStyle(
      context,
      size: 13,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    );
    final strong = AppTheme.monoStyle(context, size: 13);
    // Ad esnek değil (Flexible boş kalan yeri dağıtmaz, tutar sağa
    // yaslanmaz); uzun adlar genişliğin yarısında kesilir.
    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (leading != null)
              SizedBox(width: 62, child: Text(leading!, style: strong)),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.5),
              child: Text(
                left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: base,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                child: CustomPaint(
                  size: const Size(double.infinity, 2),
                  painter: _DashPainter(p.inkMuted, dash: 2, gap: 3),
                ),
              ),
            ),
            Text(right, style: strong),
          ],
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, {required this.dash, required this.gap});

  final Color color;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, math.min(dash, size.width - x), size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.dash != dash || old.gap != gap;
}

/// Eğik "İPTAL EDİLDİ" damgası.
class Stamp extends StatelessWidget {
  const Stamp(this.text, {super.key, this.size = 18});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return ExcludeSemantics(
      child: Transform.rotate(
        angle: -0.2,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: size * 0.5, vertical: 4),
          decoration: BoxDecoration(
            color: p.paper.withValues(alpha: 0.7),
            border: Border.all(color: p.stamp, width: 3),
          ),
          child: Text(
            AppStrings.of(context).upper(text),
            textAlign: TextAlign.center,
            style: AppTheme.weight(
              TextStyle(
                fontFamily: AppTheme.sans,
                color: p.stamp,
                fontSize: size,
                height: 1.05,
                letterSpacing: 1,
              ),
              FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Süs barkod; [seed] aynıysa çizgiler aynı.
class Barcode extends StatelessWidget {
  const Barcode({super.key, this.seed = 7, this.height = 44});

  final int seed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = SubPalette.of(context).ink;
    final random = math.Random(seed);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 44; i++) ...[
              Container(width: 1.0 + random.nextInt(3), color: ink),
              const SizedBox(width: 2),
            ],
          ],
        ),
      ),
    );
  }
}

/// Uygulama logosu: siyah kutuda limon "SUBTRACK", hafif eğik.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return Semantics(
      header: true,
      label: 'Subtrack',
      child: ExcludeSemantics(
        child: Transform.rotate(
          angle: -0.035,
          child: Container(
            color: p.ink,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(
              'SUBTRACK',
              style: AppTheme.weight(
                TextStyle(
                  fontFamily: AppTheme.sans,
                  fontSize: size,
                  // Koyu temada kutu açık renk olur; limon okunmaz.
                  color: Theme.of(context).brightness == Brightness.dark
                      ? p.ground
                      : p.accent,
                  letterSpacing: 1,
                  height: 1.1,
                ),
                FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [ChoiceGroup] içindeki bir seçenek.
class ChoiceOption {
  const ChoiceOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
}

/// Kare seçenek düğmeleri: seçili olan koyu zemin, açık yazı.
class ChoiceGroup extends StatelessWidget {
  const ChoiceGroup({super.key, required this.options});

  final List<ChoiceOption> options;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme.labelLarge;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          Semantics(
            button: true,
            selected: o.selected,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: o.onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: o.selected ? p.ink : p.paper,
                  border: Border.all(color: p.edge, width: Brutal.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (o.icon != null) ...[
                      Icon(
                        o.icon,
                        size: 18,
                        color: o.selected ? p.accent : p.inkMuted,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      o.label,
                      style: text?.copyWith(
                        color: o.selected ? p.ground : p.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
