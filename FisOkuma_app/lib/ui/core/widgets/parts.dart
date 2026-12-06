import 'package:material_ui/material_ui.dart';

import '../../../domain/checks.dart';
import '../themes/app_theme.dart';

Color levelColor(Level l, MizanPalette p) => switch (l) {
  Level.error => p.err,
  Level.warning => p.warn,
  Level.info => p.ok,
};

/// Geri okı, ortalı başlık, sağda eylem; altında ortalı açıklama.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.subtitle, this.back = true, this.leading, this.trailing});

  final String title;
  final String? subtitle;
  final bool back;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 8, 8, subtitle == null ? 8 : 14),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 48,
                child:
                    leading ??
                    // Geri gidilecek sayfa yoksa (masanın sağ bölmesinde ilk sayfa) ok gösterilmez.
                    (back && Navigator.canPop(context)
                        ? IconButton(
                            tooltip: 'Geri',
                            onPressed: () => Navigator.maybePop(context),
                            icon: Icon(Icons.arrow_back_rounded, color: p.ink),
                          )
                        : null),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title.copyWith(color: p.ink),
                ),
              ),
              SizedBox.square(dimension: 48, child: trailing),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 2, 24, 0),
              child: Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: p.ink2),
              ),
            ),
        ],
      ),
    );
  }
}

/// Beyaz, yuvarlak köşeli kart.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(18, 12, 18, 8),
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
  });

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    padding: padding,
    decoration: BoxDecoration(color: MizanPalette.of(context).card, borderRadius: BorderRadius.circular(16)),
    child: child,
  );
}

/// İki yanı çizgili ortalı etiket.
class DividerLabel extends StatelessWidget {
  const DividerLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final line = Expanded(child: Container(height: 1, color: p.line));
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(text, style: AppText.label.copyWith(color: p.muted)),
          ),
          line,
        ],
      ),
    );
  }
}

/// Bölüm etiketi: solda büyük harfli başlık, sağda bağlantı.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 18, 18, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: AppText.label.copyWith(color: p.muted, fontSize: 13)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 40)),
              child: Text(action!, style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}

/// Belge türü harfi; seçiliyken tik.
class LetterBadge extends StatelessWidget {
  const LetterBadge(this.letter, {super.key, this.selected = false});
  final String letter;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? p.accent : null,
        border: Border.all(color: selected ? p.accent : p.badge, width: 1.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: selected
          ? Icon(Icons.check_rounded, size: 18, color: p.onAccent)
          : Text(letter, style: AppText.reason.copyWith(fontSize: 13, color: p.badgeInk)),
    );
  }
}

/// Kenardan kenara alt düğme.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.label, required this.onPressed, this.top});

  final String label;
  final VoidCallback? onPressed;

  /// Düğmenin üstünde duran satır (örn. seçilen toplam).
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (top != null) Container(color: p.card, padding: const EdgeInsets.fromLTRB(24, 12, 24, 12), child: top),
        Material(
          color: onPressed == null ? p.badge : p.accent,
          child: InkWell(
            onTap: onPressed,
            child: Container(
              height: 64 + bottom,
              padding: EdgeInsets.only(bottom: bottom),
              alignment: Alignment.center,
              child: Text(label, style: AppText.button.copyWith(color: p.onAccent)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Seçim modunda "3 SEÇİLİ · seçimi kaldır".
class SelectionHeader extends StatelessWidget {
  const SelectionHeader({super.key, required this.count, required this.onClear});
  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: Text('$count SEÇİLİ', style: AppText.label.copyWith(color: p.muted, fontSize: 13)),
          ),
          TextButton(
            onPressed: onClear,
            style: TextButton.styleFrom(foregroundColor: p.accent),
            child: Text('seçimi kaldır', style: AppText.body),
          ),
        ],
      ),
    );
  }
}

/// Boş liste açıklaması.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.title, required this.text});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 48, 40, 24),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: p.ink, fontSize: 19),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: p.ink2),
          ),
        ],
      ),
    );
  }
}
