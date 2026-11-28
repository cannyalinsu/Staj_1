import 'package:material_ui/material_ui.dart';

/// Subtrack'in görünümü: "gece defteri". Koyu, sakin bir zemin; tek sinyal
/// rengi limon (yaklaşan ödeme, ana eylem). Tutarlar büyük ve eşit genişlikli
/// rakamlarla yazılır ki alt alta hizalansın.
abstract final class AppTheme {
  static ThemeData get light => _build(SubPalette.light, Brightness.light);
  static ThemeData get dark => _build(SubPalette.dark, Brightness.dark);

  /// Tutarlar için: eşit genişlikli rakamlar, sıkı harf aralığı.
  static TextStyle amount(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
        letterSpacing: -0.5,
      );

  static ThemeData _build(SubPalette p, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.accentInk,
      onSecondary: p.background,
      error: p.danger,
      onError: p.background,
      surface: p.background,
      onSurface: p.ink,
      onSurfaceVariant: p.inkMuted,
      surfaceContainerLowest: p.background,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.raised,
      surfaceContainerHighest: p.raised,
      outline: p.inkMuted,
      outlineVariant: p.line,
    );
    final base = ThemeData(
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: p.background,
      extensions: [p],
    );
    final text = base.textTheme;
    final textTheme = text.copyWith(
      displaySmall: amount(
        text.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      ).copyWith(letterSpacing: -1.5, height: 1.05),
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelMedium: text.labelMedium?.copyWith(
        color: p.inkMuted,
        letterSpacing: 0.4,
        fontWeight: FontWeight.w600,
      ),
    );
    final radius = BorderRadius.circular(16);
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: p.ink,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: textTheme.titleMedium,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accentInk,
        selectionHandleColor: p.accentInk,
        selectionColor: p.accent.withValues(alpha: 0.4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        floatingLabelStyle: TextStyle(color: p.accentInk),
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accentInk, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.danger, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.accent,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelLarge?.copyWith(color: p.ink),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(color: p.onAccent),
        checkmarkColor: p.onAccent,
        showCheckmark: false,
      ),
      dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: p.raised,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.raised,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.ink,
        contentTextStyle: TextStyle(color: p.background),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Uygulamanın renkleri. Widget'larda renk kodu yazılmaz;
/// `SubPalette.of(context)` kullanılır.
class SubPalette extends ThemeExtension<SubPalette> {
  const SubPalette({
    required this.background,
    required this.surface,
    required this.raised,
    required this.line,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.danger,
    required this.tiles,
  });

  /// Sayfa zemini.
  final Color background;

  /// Kartlar, alanlar.
  final Color surface;

  /// Diyalog, alt sayfa, seçili olmayan küçük öğeler.
  final Color raised;
  final Color line;
  final Color ink;
  final Color inkMuted;

  /// Sinyal rengi (dolgu olarak): ana eylem, yaklaşan ödeme.
  final Color accent;
  final Color onAccent;

  /// Sinyal renginin zemin üstünde okunabilir yazı hali.
  final Color accentInk;
  final Color danger;

  /// Abonelik karolarının renkleri ([Subscription.colorIndex]).
  final List<Color> tiles;

  static SubPalette of(BuildContext context) =>
      Theme.of(context).extension<SubPalette>()!;

  Color tile(int index) => tiles[index % tiles.length];

  static const _tiles = [
    Color(0xFFE8664A),
    Color(0xFFF2B33D),
    Color(0xFF45B486),
    Color(0xFF3D8BDB),
    Color(0xFF8B6CE0),
    Color(0xFFDE5896),
    Color(0xFF26AFBD),
    Color(0xFF8E9993),
  ];

  static const dark = SubPalette(
    background: Color(0xFF0D1110),
    surface: Color(0xFF161C1A),
    raised: Color(0xFF1E2623),
    line: Color(0xFF29322E),
    ink: Color(0xFFEDF1EE),
    inkMuted: Color(0xFF8B9690),
    accent: Color(0xFFD4F46B),
    onAccent: Color(0xFF111605),
    accentInk: Color(0xFFD4F46B),
    danger: Color(0xFFFF7B6B),
    tiles: _tiles,
  );

  static const light = SubPalette(
    background: Color(0xFFF3F4EF),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFE8EAE3),
    line: Color(0xFFDCDFD6),
    ink: Color(0xFF111613),
    inkMuted: Color(0xFF5D6862),
    accent: Color(0xFFD4F46B),
    onAccent: Color(0xFF111605),
    accentInk: Color(0xFF4A6600),
    danger: Color(0xFFC63A2B),
    tiles: _tiles,
  );

  @override
  SubPalette copyWith() => this;

  @override
  SubPalette lerp(SubPalette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return SubPalette(
      background: c(background, other.background),
      surface: c(surface, other.surface),
      raised: c(raised, other.raised),
      line: c(line, other.line),
      ink: c(ink, other.ink),
      inkMuted: c(inkMuted, other.inkMuted),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentInk: c(accentInk, other.accentInk),
      danger: c(danger, other.danger),
      tiles: [
        for (var i = 0; i < tiles.length; i++) c(tiles[i], other.tiles[i]),
      ],
    );
  }

  /// Karo üstündeki harfin rengi: açık karoda koyu, koyu karoda beyaz.
  static Color onTile(Color tile) =>
      tile.computeLuminance() > 0.45 ? const Color(0xFF111613) : Colors.white;
}
