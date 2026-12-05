import 'package:material_ui/material_ui.dart';

import '../../../domain/signal.dart';

/// "Temiz defter" paleti: beyaz zemin, koyu mürekkep, açık mavi plan alanı,
/// sinyal için yeşil→limon→kehribar→kırmızı.
@immutable
class CekimPalette extends ThemeExtension<CekimPalette> {
  const CekimPalette({
    required this.bg,
    required this.ink,
    required this.inkSoft,
    required this.line,
    required this.field,
    required this.room,
    required this.wall,
    required this.accent,
    required this.button,
    required this.buttonEdge,
    required this.onButton,
    required this.excellent,
    required this.good,
    required this.weak,
    required this.poor,
  });

  final Color bg;
  final Color ink;
  final Color inkSoft;
  final Color line;

  /// Plan kartının içindeki zemin.
  final Color field;
  final Color room;
  final Color wall;
  final Color accent;
  final Color button;
  final Color buttonEdge;
  final Color onButton;
  final Color excellent;
  final Color good;
  final Color weak;
  final Color poor;

  static const light = CekimPalette(
    bg: Color(0xFFFFFFFF),
    ink: Color(0xFF161616),
    inkSoft: Color(0xFF6E6E73),
    line: Color(0xFFE6E6E8),
    field: Color(0xFFE5EAFB),
    room: Color(0xFFF6F7FA),
    wall: Color(0xFFA9B5CB),
    accent: Color(0xFF4A63E7),
    button: Color(0xFF353535),
    buttonEdge: Color(0xFF0E0E0E),
    onButton: Color(0xFFFFFFFF),
    excellent: Color(0xFF2FBF5B),
    good: Color(0xFFA5CF1E),
    weak: Color(0xFFF2AE1C),
    poor: Color(0xFFEC4B3B),
  );

  static const dark = CekimPalette(
    bg: Color(0xFF111113),
    ink: Color(0xFFF2F2F4),
    inkSoft: Color(0xFF9C9CA3),
    line: Color(0xFF2A2A2E),
    field: Color(0xFF1B2034),
    room: Color(0xFF23262F),
    wall: Color(0xFF5A6684),
    accent: Color(0xFF8C9DFF),
    button: Color(0xFFF2F2F4),
    buttonEdge: Color(0xFF8E8E95),
    onButton: Color(0xFF111113),
    excellent: Color(0xFF3CCB68),
    good: Color(0xFFB2DA2C),
    weak: Color(0xFFF5B935),
    poor: Color(0xFFF2604F),
  );

  static CekimPalette of(BuildContext context) =>
      Theme.of(context).extension<CekimPalette>()!;

  Color level(SignalLevel l) => switch (l) {
    SignalLevel.excellent => excellent,
    SignalLevel.good => good,
    SignalLevel.weak => weak,
    SignalLevel.poor => poor,
  };

  /// Sonuç paneli gibi geniş alanlar için seviyenin açık tonu.
  Color tint(SignalLevel l) => Color.lerp(bg, level(l), 0.2)!;

  /// dBm değerini ısı rengine çevirir.
  Color heat(double rssi) {
    const stops = [-88.0, -75.0, -67.0, -55.0, -45.0];
    final colors = [poor, weak, good, excellent, excellent];
    if (rssi <= stops.first) return colors.first;
    for (var i = 1; i < stops.length; i++) {
      if (rssi <= stops[i]) {
        final t = (rssi - stops[i - 1]) / (stops[i] - stops[i - 1]);
        return Color.lerp(colors[i - 1], colors[i], t)!;
      }
    }
    return colors.last;
  }

  @override
  CekimPalette copyWith() => this;

  @override
  CekimPalette lerp(ThemeExtension<CekimPalette>? other, double t) =>
      t < 0.5 || other is! CekimPalette ? this : other;
}

class AppTheme {
  static const font = 'Manrope';

  static ThemeData light() => _build(CekimPalette.light, Brightness.light);
  static ThemeData dark() => _build(CekimPalette.dark, Brightness.dark);

  static ThemeData _build(CekimPalette p, Brightness b) {
    final base = ThemeData(brightness: b, useMaterial3: true, fontFamily: font);
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.accent,
        brightness: b,
        surface: p.bg,
      ).copyWith(primary: p.accent, onSurface: p.ink),
      textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.bg,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(backgroundColor: p.bg),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.button,
        contentTextStyle: TextStyle(fontFamily: font, color: p.onButton, fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.room,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.line, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.line, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accent, width: 2),
        ),
      ),
      extensions: [p],
    );
  }
}

/// Metin stilleri tek yerde.
abstract final class AppText {
  static const title = TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15, letterSpacing: -0.6);
  static const heading = TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3);
  static const body = TextStyle(fontSize: 17, fontWeight: FontWeight.w500, height: 1.45);
  static const label = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
  static const small = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
}
