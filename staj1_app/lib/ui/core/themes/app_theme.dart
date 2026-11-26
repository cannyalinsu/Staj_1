import 'package:material_ui/material_ui.dart';

/// Uygulamanın tasarım kimliği: "kağıt ve mürekkep".
///
/// Sıcak kağıt zemin, mürekkep laciverti yazı, başlıklarda serif yazı tipi
/// ve tek vurgu rengi olarak fosforlu sarı (sadece sabitlenmiş notlarda).
/// Renkler tek tek bileşenlere değil, buradaki semantik değerlere bağlıdır.
abstract final class AppTheme {
  static ThemeData get light => _build(NotesPalette.light, Brightness.light);
  static ThemeData get dark => _build(NotesPalette.dark, Brightness.dark);

  /// Android'in yerleşik serif yazı tipi (Noto Serif); uygulamaya font eklemez.
  static const serif = 'serif';

  static ThemeData _build(NotesPalette p, Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: p.primary,
          brightness: brightness,
        ).copyWith(
          primary: p.primary,
          onPrimary: p.paper,
          surface: p.paper,
          onSurface: p.ink,
          onSurfaceVariant: p.inkMuted,
          surfaceContainerLowest: p.sheet,
          surfaceContainerLow: p.sheet,
          surfaceContainer: p.sheet,
          surfaceContainerHigh: p.sheetHigh,
          surfaceContainerHighest: p.sheetHigh,
          outline: p.inkMuted,
          outlineVariant: p.hairline,
          tertiary: p.accentText,
        );

    final base = ThemeData(colorScheme: scheme, brightness: brightness);
    final text = base.textTheme;
    TextStyle? serif(TextStyle? s, FontWeight w) => s?.copyWith(
      fontFamily: AppTheme.serif,
      fontWeight: w,
      color: p.ink,
      letterSpacing: -0.2,
    );

    final textTheme = text.copyWith(
      displaySmall: serif(text.displaySmall, FontWeight.w600),
      headlineLarge: serif(text.headlineLarge, FontWeight.w600),
      headlineMedium: serif(text.headlineMedium, FontWeight.w600),
      headlineSmall: serif(text.headlineSmall, FontWeight.w600),
      titleLarge: serif(text.titleLarge, FontWeight.w600),
      titleMedium: serif(text.titleMedium, FontWeight.w600),
      labelMedium: text.labelMedium?.copyWith(
        color: p.inkMuted,
        letterSpacing: 1.1,
        fontWeight: FontWeight.w600,
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: p.paper,
      textTheme: textTheme,
      extensions: [p],
      appBarTheme: AppBarTheme(
        backgroundColor: p.paper,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        titleTextStyle: textTheme.titleLarge,
      ),
      dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        elevation: 0,
        color: p.sheet,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.hairline),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.ink,
        foregroundColor: p.paper,
        elevation: 3,
        highlightElevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.paper,
        selectedColor: p.ink,
        secondarySelectedColor: p.ink,
        labelStyle: TextStyle(color: p.ink, fontWeight: FontWeight.w500),
        secondaryLabelStyle: TextStyle(
          color: p.paper,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(color: p.hairline),
        checkmarkColor: p.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: p.sheet,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: p.paper,
        indicatorColor: p.highlighter,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.ink,
        contentTextStyle: TextStyle(color: p.paper),
        actionTextColor: p.highlighter,
      ),
      dialogTheme: DialogThemeData(backgroundColor: p.sheet),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.sheet),
    );
  }
}

/// Uygulamanın semantik renkleri. Widget'lar renk kodu yazmaz,
/// `NotesPalette.of(context)` ile buradan alır.
class NotesPalette extends ThemeExtension<NotesPalette> {
  const NotesPalette({
    required this.paper,
    required this.sheet,
    required this.sheetHigh,
    required this.ink,
    required this.inkMuted,
    required this.hairline,
    required this.primary,
    required this.highlighter,
    required this.onHighlighter,
    required this.accentText,
  });

  /// Sayfa zemini (sıcak kağıt).
  final Color paper;

  /// Zeminden bir ton açık/koyu yüzeyler (araç çubuğu, diyalog).
  final Color sheet;
  final Color sheetHigh;

  /// Ana yazı rengi ve ikincil yazı rengi.
  final Color ink;
  final Color inkMuted;

  /// Bölümleri ayıran ince çizgiler.
  final Color hairline;

  /// Etkileşim rengi (mürekkep laciverti).
  final Color primary;

  /// Fosforlu sarı: yalnızca sabitlenmiş notlar ve seçili menü öğesi.
  final Color highlighter;
  final Color onHighlighter;

  /// Etiketler gibi ikincil vurgular.
  final Color accentText;

  static const light = NotesPalette(
    paper: Color(0xFFF6F1E7),
    sheet: Color(0xFFFBF8F1),
    sheetHigh: Color(0xFFEFE8DA),
    ink: Color(0xFF1F2430),
    inkMuted: Color(0xFF656B76),
    hairline: Color(0xFFE2D9C8),
    primary: Color(0xFF24426B),
    highlighter: Color(0xFFF5D565),
    onHighlighter: Color(0xFF2A2412),
    accentText: Color(0xFF8A5A1C),
  );

  static const dark = NotesPalette(
    paper: Color(0xFF15171C),
    sheet: Color(0xFF1C1F26),
    sheetHigh: Color(0xFF252932),
    ink: Color(0xFFECE6DA),
    inkMuted: Color(0xFF9CA2AC),
    hairline: Color(0xFF2D313A),
    primary: Color(0xFF9DB9E3),
    highlighter: Color(0xFFE3BE45),
    onHighlighter: Color(0xFF1E1A0C),
    accentText: Color(0xFFE0B36E),
  );

  static NotesPalette of(BuildContext context) =>
      Theme.of(context).extension<NotesPalette>() ?? light;

  @override
  NotesPalette copyWith() => this;

  @override
  NotesPalette lerp(NotesPalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return NotesPalette(
      paper: l(paper, other.paper),
      sheet: l(sheet, other.sheet),
      sheetHigh: l(sheetHigh, other.sheetHigh),
      ink: l(ink, other.ink),
      inkMuted: l(inkMuted, other.inkMuted),
      hairline: l(hairline, other.hairline),
      primary: l(primary, other.primary),
      highlighter: l(highlighter, other.highlighter),
      onHighlighter: l(onHighlighter, other.onHighlighter),
      accentText: l(accentText, other.accentText),
    );
  }
}
