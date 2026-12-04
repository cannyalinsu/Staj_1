import 'package:material_ui/material_ui.dart';

/// "Telemetri" paleti: grafit gradyan, sakin çelik mavisi, yalnız canlı
/// bağlantıda yanan yeşil, eylem butonunda indigo parıltı.
@immutable
class KopruPalette extends ThemeExtension<KopruPalette> {
  const KopruPalette({
    required this.bgTop,
    required this.bgBottom,
    required this.panel,
    required this.panelHigh,
    required this.stroke,
    required this.text,
    required this.muted,
    required this.faint,
    required this.track,
    required this.steel,
    required this.electric,
    required this.live,
    required this.indigo,
    required this.danger,
  });

  final Color bgTop;
  final Color bgBottom;
  final Color panel;
  final Color panelHigh;
  final Color stroke;
  final Color text;
  final Color muted;
  final Color faint;

  /// Halka göstergelerin boş kısmı.
  final Color track;
  final Color steel;
  final Color electric;
  final Color live;
  final Color indigo;
  final Color danger;

  static const dark = KopruPalette(
    bgTop: Color(0xFF1D242B),
    bgBottom: Color(0xFF0A0D10),
    panel: Color(0xFF1E252C),
    panelHigh: Color(0xFF283038),
    stroke: Color(0x14FFFFFF),
    text: Color(0xFFF2F4F5),
    muted: Color(0xFF8D979F),
    faint: Color(0xFF59626A),
    track: Color(0xFF2C343C),
    steel: Color(0xFF7FA8CB),
    electric: Color(0xFF1E9DF2),
    live: Color(0xFF27E04B),
    indigo: Color(0xFF7A73FF),
    danger: Color(0xFFFF5D61),
  );

  static KopruPalette of(BuildContext context) =>
      Theme.of(context).extension<KopruPalette>()!;

  @override
  KopruPalette copyWith() => this;

  @override
  KopruPalette lerp(KopruPalette? other, double t) => this;
}

abstract final class AppTheme {
  static const sans = 'Barlow';

  /// Sayılar ve büyük göstergeler.
  static const numeric = 'BarlowCondensed';

  /// WHOOP'taki gibi büyük harfli, aralıklı bölüm başlığı.
  static TextStyle label(KopruPalette p, {double size = 13, Color? color}) =>
      TextStyle(
        fontFamily: sans,
        fontSize: size,
        fontWeight: FontWeight.w700,
        letterSpacing: size * 0.17,
        color: color ?? p.text,
        height: 1.2,
      );

  static TextStyle number(KopruPalette p, double size, {Color? color}) =>
      TextStyle(
        fontFamily: numeric,
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color ?? p.text,
        height: 1,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static ThemeData build() {
    const p = KopruPalette.dark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: sans,
      scaffoldBackgroundColor: p.bgBottom,
      colorScheme: ColorScheme.dark(
        primary: p.text,
        onPrimary: p.bgBottom,
        secondary: p.steel,
        surface: p.panel,
        onSurface: p.text,
        error: p.danger,
      ),
      extensions: const [p],
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: p.text,
        displayColor: p.text,
        fontFamily: sans,
      ),
      splashFactory: InkSparkle.splashFactory,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.panelHigh,
        hintStyle: TextStyle(color: p.faint),
        labelStyle: TextStyle(color: p.muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: p.steel, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.panelHigh,
        contentTextStyle: TextStyle(color: p.text, fontFamily: sans),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.panel,
        showDragHandle: true,
        dragHandleColor: p.faint,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    );
  }
}
