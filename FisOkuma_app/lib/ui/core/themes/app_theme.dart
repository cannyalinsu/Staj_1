import 'package:material_ui/material_ui.dart';

/// "Sakin lacivert" renkleri. Widget'larda renk kodu yazma, bunu kullan.
@immutable
class MizanPalette extends ThemeExtension<MizanPalette> {
  const MizanPalette({
    required this.bg,
    required this.card,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.line,
    required this.badge,
    required this.badgeInk,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.ok,
    required this.warn,
    required this.err,
    required this.warnSoft,
    required this.errSoft,
  });

  final Color bg, card, ink, ink2, muted, line, badge, badgeInk;
  final Color accent, onAccent, accentSoft, ok, warn, err, warnSoft, errSoft;

  static const light = MizanPalette(
    bg: Color(0xFFEEF1F5),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF1B2A4E),
    ink2: Color(0xFF3D4A66),
    muted: Color(0xFF5D6780),
    line: Color(0xFFE1E5EC),
    badge: Color(0xFF9AA3B5),
    badgeInk: Color(0xFF4A5468),
    accent: Color(0xFF1F5BC4),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE6EEFB),
    ok: Color(0xFF1E7B45),
    warn: Color(0xFFA3560A),
    err: Color(0xFFB42318),
    warnSoft: Color(0xFFFBF1E4),
    errSoft: Color(0xFFFBEAE8),
  );

  static MizanPalette of(BuildContext c) => Theme.of(c).extension<MizanPalette>()!;

  @override
  MizanPalette copyWith() => this;

  @override
  MizanPalette lerp(MizanPalette? other, double t) => other ?? this;
}

/// Yazı ölçüleri (Figtree).
abstract final class AppText {
  static const _f = 'Figtree';
  static const title = TextStyle(fontFamily: _f, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.2);
  static const big = TextStyle(fontFamily: _f, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6, fontFeatures: [FontFeature.tabularFigures()]);
  static const body = TextStyle(fontFamily: _f, fontSize: 15, height: 1.45);
  static const label = TextStyle(fontFamily: _f, fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.6);
  static const row = TextStyle(fontFamily: _f, fontSize: 16, fontWeight: FontWeight.w500);
  static const reason = TextStyle(fontFamily: _f, fontSize: 12.5, fontWeight: FontWeight.w600);
  static const amount = TextStyle(fontFamily: _f, fontSize: 16, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]);
  static const button = TextStyle(fontFamily: _f, fontSize: 18, fontWeight: FontWeight.w700);
}

abstract final class AppTheme {
  static ThemeData light() {
    const p = MizanPalette.light;
    final scheme = ColorScheme.fromSeed(seedColor: p.accent, surface: p.card).copyWith(
      primary: p.accent,
      onPrimary: p.onAccent,
      onSurface: p.ink,
      error: p.err,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      fontFamily: 'Figtree',
      extensions: const [p],
      textTheme: const TextTheme().apply(bodyColor: p.ink, displayColor: p.ink),
      splashFactory: InkSparkle.splashFactory,
      textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.ink,
        contentTextStyle: AppText.body.copyWith(color: p.card, height: 1.2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.badge),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.line),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    );
  }
}
