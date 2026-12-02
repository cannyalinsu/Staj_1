import 'package:material_ui/material_ui.dart';

/// "Şerit metre" paleti: milimetrik kağıt, grafit mürekkep, metre sarısı,
/// ölçü çizgisi kırmızısı. Widget'larda renk kodu yazma, buradan al.
@immutable
class OdaPalette extends ThemeExtension<OdaPalette> {
  const OdaPalette({
    required this.paper,
    required this.card,
    required this.grid,
    required this.ink,
    required this.inkSoft,
    required this.tape,
    required this.onTape,
    required this.dimension,
  });

  final Color paper;
  final Color card;
  final Color grid;
  final Color ink;
  final Color inkSoft;
  final Color tape;
  final Color onTape;
  final Color dimension;

  static const light = OdaPalette(
    paper: Color(0xFFF4F1E8),
    card: Color(0xFFFBF9F3),
    grid: Color(0xFFDDD6C3),
    ink: Color(0xFF26282B),
    inkSoft: Color(0xFF5F6267),
    tape: Color(0xFFF2B705),
    onTape: Color(0xFF26282B),
    dimension: Color(0xFFC0432A),
  );

  static const dark = OdaPalette(
    paper: Color(0xFF1B1C1E),
    card: Color(0xFF242528),
    grid: Color(0xFF34363A),
    ink: Color(0xFFECE8DE),
    inkSoft: Color(0xFFA4A29A),
    tape: Color(0xFFF2B705),
    onTape: Color(0xFF1B1C1E),
    dimension: Color(0xFFE5704F),
  );

  static OdaPalette of(BuildContext context) =>
      Theme.of(context).extension<OdaPalette>()!;

  @override
  OdaPalette copyWith() => this;

  @override
  OdaPalette lerp(OdaPalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return OdaPalette(
      paper: l(paper, other.paper),
      card: l(card, other.card),
      grid: l(grid, other.grid),
      ink: l(ink, other.ink),
      inkSoft: l(inkSoft, other.inkSoft),
      tape: l(tape, other.tape),
      onTape: l(onTape, other.onTape),
      dimension: l(dimension, other.dimension),
    );
  }
}

abstract final class AppTheme {
  /// Ölçüler için eş genişlikli rakamlar.
  static const figures = [FontFeature.tabularFigures()];

  static ThemeData light() => _build(OdaPalette.light, Brightness.light);
  static ThemeData dark() => _build(OdaPalette.dark, Brightness.dark);

  static ThemeData _build(OdaPalette p, Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: p.tape, brightness: b)
        .copyWith(
          primary: p.ink,
          onPrimary: p.paper,
          secondary: p.tape,
          onSecondary: p.onTape,
          surface: p.paper,
          onSurface: p.ink,
          onSurfaceVariant: p.inkSoft,
          error: p.dimension,
          outline: p.grid,
          outlineVariant: p.grid,
        );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final text = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink);
    return base.copyWith(
      scaffoldBackgroundColor: p.paper,
      extensions: [p],
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        labelSmall: text.labelSmall?.copyWith(
          letterSpacing: 1.4,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.paper,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: p.grid),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.tape,
        foregroundColor: p.onTape,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.ink,
          foregroundColor: p.paper,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    );
  }
}
