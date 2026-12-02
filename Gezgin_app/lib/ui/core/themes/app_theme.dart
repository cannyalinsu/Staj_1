import 'package:material_ui/material_ui.dart';

/// "Saha defteri" paleti: krem kağıt, orman yeşili mürekkep, turuncu iz.
@immutable
class GezginPalette extends ThemeExtension<GezginPalette> {
  const GezginPalette({
    required this.paper,
    required this.ink,
    required this.inkSoft,
    required this.trail,
    required this.panel,
    required this.line,
  });

  final Color paper;
  final Color ink;
  final Color inkSoft;
  final Color trail;
  final Color panel;
  final Color line;

  static const light = GezginPalette(
    paper: Color(0xFFF4EFE3),
    ink: Color(0xFF1F3A2E),
    inkSoft: Color(0xFF5E6F63),
    trail: Color(0xFFD9622B),
    panel: Color(0xFFFBF8EF),
    line: Color(0xFFD8D0BC),
  );

  static const dark = GezginPalette(
    paper: Color(0xFF14201A),
    ink: Color(0xFFE9E4D2),
    inkSoft: Color(0xFF9DAA9F),
    trail: Color(0xFFE8783D),
    panel: Color(0xFF1C2B23),
    line: Color(0xFF2E4137),
  );

  static GezginPalette of(BuildContext context) =>
      Theme.of(context).extension<GezginPalette>()!;

  @override
  GezginPalette copyWith() => this;

  @override
  GezginPalette lerp(ThemeExtension<GezginPalette>? other, double t) {
    if (other is! GezginPalette) return this;
    return GezginPalette(
      paper: Color.lerp(paper, other.paper, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      trail: Color.lerp(trail, other.trail, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      line: Color.lerp(line, other.line, t)!,
    );
  }
}

class AppTheme {
  static const serif = 'serif';

  static ThemeData light() => _build(GezginPalette.light, Brightness.light);
  static ThemeData dark() => _build(GezginPalette.dark, Brightness.dark);

  static ThemeData _build(GezginPalette p, Brightness b) {
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      scaffoldBackgroundColor: p.paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.trail,
        brightness: b,
        surface: p.paper,
      ).copyWith(primary: p.trail, onSurface: p.ink),
      dialogTheme: DialogThemeData(backgroundColor: p.panel),
      popupMenuTheme: PopupMenuThemeData(color: p.panel),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.panel),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.ink : p.panel,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.paper : p.ink,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: p.line)),
        ),
      ),
      extensions: [p],
    );
  }
}
