import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../themes/app_theme.dart';

/// Ekran arka planı: üstte grafit, altta neredeyse siyah; sol üstte hafif
/// indigo parıltı.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child, this.glow = true});

  final Widget child;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.bgTop, p.bgBottom],
        ),
      ),
      child: glow
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-1.1, -1.05),
                  radius: 1.1,
                  colors: [
                    p.indigo.withValues(alpha: 0.13),
                    Colors.transparent,
                  ],
                ),
              ),
              child: child,
            )
          : child,
    );
  }
}

/// Büyük köşeli koyu kart.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.onTap,
    this.onLongPress,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Sağ altta hafif renk sızıntısı (WHOOP'taki yeşil kart gibi).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final radius = BorderRadius.circular(26);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: p.stroke),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              p.panelHigh,
              tint == null ? p.panel : Color.lerp(p.panel, tint, 0.28)!,
            ],
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Büyük harfli, aralıklı başlık; isteğe bağlı sağ ok.
class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.text, {
    super.key,
    this.chevron = false,
    this.color,
    this.size = 13,
  });

  final String text;
  final bool chevron;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final style = AppTheme.label(p, size: size, color: color);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            upperTr(text),
            style: style,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (chevron) ...[
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, size: size + 7, color: style.color),
        ],
      ],
    );
  }
}

/// Hap biçimli buton. [solid] beyaz dolgu, değilse beyaz çerçeve.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.solid = false,
    this.icon,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool solid;
  final IconData? icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final fg = solid ? p.bgBottom : (danger ? p.danger : p.text);
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: solid ? p.text : Colors.transparent,
        shape: StadiumBorder(
          side: solid
              ? BorderSide.none
              : BorderSide(color: danger ? p.danger : p.text, width: 2),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 28),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: fg),
                  const SizedBox(width: 10),
                ],
                Text(
                  upperTr(label),
                  style: AppTheme.label(p, size: 15, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Üst çubuktaki koyu hap: durum noktası + metin.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: ShapeDecoration(
        color: p.panelHigh.withValues(alpha: 0.85),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 8),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(upperTr(text), style: AppTheme.label(p, size: 13)),
        ],
      ),
    );
  }
}

/// Uygulama işareti: halka içinde köprü kemeri.
class KopruMark extends StatelessWidget {
  const KopruMark({super.key, this.size = 40, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? KopruPalette.of(context).text;
    return CustomPaint(size: Size.square(size), painter: _MarkPainter(c));
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.06
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(size.center(Offset.zero), s * 0.46, stroke);
    // Kemer ve iki ayak.
    final arch = Path()
      ..moveTo(s * 0.26, s * 0.64)
      ..quadraticBezierTo(s * 0.5, s * 0.22, s * 0.74, s * 0.64);
    canvas.drawPath(arch, stroke..strokeWidth = s * 0.075);
    canvas.drawLine(
      Offset(s * 0.2, s * 0.64),
      Offset(s * 0.8, s * 0.64),
      stroke,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

/// Büyük dokunma alanı: indigo halkalı ikon, başlık ve açıklama
/// ("Telefon panosunu gönder", "Dosya gönder").
class ActionPanel extends StatelessWidget {
  const ActionPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(22),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.indigo, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: p.indigo.withValues(alpha: 0.3),
                  blurRadius: 16,
                ),
              ],
            ),
            child: Icon(icon, color: p.text, size: 26),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel(title, size: 14),
                const SizedBox(height: 4),
                Text(subtitle, style: TextStyle(color: p.muted, fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// İki ya da daha fazla bölüm arasında geçiş: seçili olan beyaz hap.
class SegmentSwitch extends StatelessWidget {
  const SegmentSwitch({
    super.key,
    required this.labels,
    required this.index,
    required this.onSelect,
    this.dots = const {},
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelect;

  /// Yanında canlı nokta gösterilecek bölümler (ör. süren aktarım).
  final Set<int> dots;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: p.panelHigh,
        shape: StadiumBorder(side: BorderSide(color: p.stroke)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onSelect(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: ShapeDecoration(
                  color: i == index ? p.text : Colors.transparent,
                  shape: const StadiumBorder(),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SectionLabel(
                      labels[i],
                      size: 12,
                      color: i == index ? p.bgBottom : p.muted,
                    ),
                    if (dots.contains(i)) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.electric,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Açık/Kapalı hap düğmesi.
class TogglePill extends StatelessWidget {
  const TogglePill({
    super.key,
    required this.on,
    required this.onTap,
    this.labels = const ('Açık', 'Kapalı'),
  });
  final bool on;
  final VoidCallback onTap;
  final (String, String) labels;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: on ? p.text : p.panelHigh,
      shape: StadiumBorder(side: BorderSide(color: on ? p.text : p.stroke)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SectionLabel(
            on ? labels.$1 : labels.$2,
            size: 12,
            color: on ? p.bgBottom : p.muted,
          ),
        ),
      ),
    );
  }
}
