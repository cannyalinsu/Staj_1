import 'package:material_ui/material_ui.dart';

import '../themes/app_theme.dart';

/// Buzdolabı kapısı zemini: sağ kenarda krom kol, içerik kaydırılabilir.
class Door extends StatelessWidget {
  const Door({
    super.key,
    required this.children,
    this.leading,
    this.trailing,
    this.bottom,
  });

  final List<Widget> children;
  final Widget? leading;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return Scaffold(
      bottomNavigationBar: bottom,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [p.door, p.door, p.doorShade]),
        ),
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                right: 6,
                top: 96,
                child: Container(
                  width: 10,
                  height: 180,
                  decoration: BoxDecoration(
                    color: p.chrome,
                    borderRadius: BorderRadius.circular(5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        offset: Offset(-2, 3),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 32, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 56,
                            child: Row(
                              children: [?leading, const Spacer(), ?trailing],
                            ),
                          ),
                          ...children,
                        ],
                      ),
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

/// Mıknatısla tutturulmuş kağıt.
class PinnedPaper extends StatelessWidget {
  const PinnedPaper({
    super.key,
    required this.child,
    this.magnet = 0,
    this.angle = 0,
  });

  final Widget child;
  final int magnet;

  /// Radyan; kağıt hafif eğik durur.
  final double angle;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return Transform.rotate(
      angle: angle,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            decoration: BoxDecoration(
              color: p.paper,
              borderRadius: BorderRadius.circular(2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  offset: Offset(1, 4),
                  blurRadius: 8,
                ),
              ],
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: p.ink),
              child: child,
            ),
          ),
          Magnet(color: p.magnets[magnet % p.magnets.length], size: 24),
        ],
      ),
    );
  }
}

/// Yuvarlak mıknatıs; [label] verilirse baş harf gösterir.
class Magnet extends StatelessWidget {
  const Magnet({super.key, required this.color, this.size = 56, this.label});

  final Color color;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: const Color(0x33FFFFFF), width: size / 16),
      boxShadow: const [
        BoxShadow(
          color: Color(0x55000000),
          offset: Offset(1, 3),
          blurRadius: 4,
        ),
      ],
    ),
    child: label == null
        ? null
        : Text(
            label!,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.42,
              fontWeight: FontWeight.w800,
            ),
          ),
  );
}

/// Başlık: her harf ayrı renkte, hafif eğik mıknatıs harf.
class MagnetLetters extends StatelessWidget {
  const MagnetLetters(this.text, {super.key, this.size = 52});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    var i = 0;
    Widget letter(String c) {
      final n = i++;
      final base = p.magnets[n % p.magnets.length];
      return Transform.rotate(
        angle: const [-0.06, 0.05, -0.02, 0.07, -0.05][n % 5],
        child: Text(
          c,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            // Koyu kapıda harfler okunur kalsın.
            color: dark ? Color.lerp(base, Colors.white, 0.5) : base,
            fontSize: size,
            height: 1.1,
            fontWeight: FontWeight.w800,
            shadows: const [
              Shadow(
                color: Color(0x40000000),
                offset: Offset(1, 2),
                blurRadius: 2,
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      header: true,
      label: text,
      excludeSemantics: true,
      child: Wrap(
        spacing: size * 0.3,
        children: [
          for (final word in text.split(' '))
            Wrap(children: [for (final c in word.characters) letter(c)]),
        ],
      ),
    );
  }
}

/// Ana eylem: kalın mıknatıs şerit.
class MagnetButton extends StatelessWidget {
  const MagnetButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.color = 0,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  final int color;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final bg = p.magnets[color];
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: Colors.white,
          disabledBackgroundColor: bg.withValues(alpha: 0.55),
          disabledForegroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: AppTheme.display,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: busy
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 22),
                    const SizedBox(width: 10),
                  ],
                  Flexible(child: Text(label)),
                ],
              ),
      ),
    );
  }
}

/// Kağıt üstünde seçenek.
class PaperChip extends StatelessWidget {
  const PaperChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: p.paper,
      selectedColor: p.ink,
      side: BorderSide(color: p.ink),
      labelStyle: TextStyle(
        fontFamily: AppTheme.display,
        fontWeight: FontWeight.w600,
        color: selected ? p.paper : p.ink,
      ),
    );
  }
}

/// Kağıt üstünde çizgiye yazılan alan.
class PaperField extends StatelessWidget {
  const PaperField({
    super.key,
    required this.controller,
    required this.label,
    this.maxLength,
    this.capitalization = TextCapitalization.sentences,
    this.onSubmitted,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final int? maxLength;
  final TextCapitalization capitalization;
  final VoidCallback? onSubmitted;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return TextField(
      controller: controller,
      maxLength: maxLength,
      textCapitalization: capitalization,
      keyboardType: keyboardType,
      autocorrect: false,
      onSubmitted: (_) => onSubmitted?.call(),
      cursorColor: p.ink,
      style: TextStyle(
        fontFamily: AppTheme.hand,
        fontSize: 28,
        fontWeight: FontWeight.w600,
        color: p.ink,
      ),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        labelStyle: TextStyle(
          fontFamily: AppTheme.display,
          fontSize: 16,
          color: p.inkSoft,
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: p.inkSoft),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: p.ink, width: 2),
        ),
      ),
    );
  }
}
