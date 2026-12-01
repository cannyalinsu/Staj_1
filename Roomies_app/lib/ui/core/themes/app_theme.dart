import 'package:material_ui/material_ui.dart';

/// "Buzdolabı kapısı": emaye zemin, kağıtlar ve renkli mıknatıslar.
class DoorPalette extends ThemeExtension<DoorPalette> {
  const DoorPalette({
    required this.door,
    required this.doorShade,
    required this.onDoor,
    required this.chrome,
    required this.paper,
    required this.ink,
    required this.inkSoft,
    required this.error,
    required this.magnets,
  });

  final Color door;
  final Color doorShade;
  final Color onDoor;
  final Color chrome;
  final Color paper;
  final Color ink;
  final Color inkSoft;
  final Color error;

  /// Her ev arkadaşının kendi rengi.
  final List<Color> magnets;

  static DoorPalette of(BuildContext context) =>
      Theme.of(context).extension<DoorPalette>()!;

  static const _magnets = [
    Color(0xFFC8321F), // domates
    Color(0xFF1F55B5), // kobalt
    Color(0xFF2B7A3D), // yaprak
    Color(0xFF8A3A8F), // erik
    Color(0xFFB04A00), // kavuniçi
    Color(0xFF0F6F78), // petrol
  ];

  static const light = DoorPalette(
    door: Color(0xFFA9D3C8),
    doorShade: Color(0xFF8FBFB3),
    onDoor: Color(0xFF12312B),
    chrome: Color(0xFFE9EEEC),
    paper: Color(0xFFFFFBEF),
    ink: Color(0xFF1E2422),
    inkSoft: Color(0xFF59615E),
    error: Color(0xFFB3261E),
    magnets: _magnets,
  );

  static const dark = DoorPalette(
    door: Color(0xFF17322E),
    doorShade: Color(0xFF0F2522),
    onDoor: Color(0xFFDDEFEA),
    chrome: Color(0xFF6F827D),
    paper: Color(0xFFF5EFE0),
    ink: Color(0xFF1E2422),
    inkSoft: Color(0xFF555C59),
    error: Color(0xFFA3221A),
    magnets: _magnets,
  );

  @override
  DoorPalette copyWith() => this;

  @override
  DoorPalette lerp(DoorPalette? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

abstract final class AppTheme {
  static const display = 'Bricolage';
  static const hand = 'Caveat';

  static ThemeData get light => _build(DoorPalette.light, Brightness.light);
  static ThemeData get dark => _build(DoorPalette.dark, Brightness.dark);

  static ThemeData _build(DoorPalette p, Brightness brightness) => ThemeData(
    brightness: brightness,
    fontFamily: display,
    scaffoldBackgroundColor: p.door,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.magnets[0],
      brightness: brightness,
      primary: p.magnets[0],
      onPrimary: Colors.white,
      surface: p.paper,
      onSurface: p.ink,
      error: p.error,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.doorShade,
      indicatorColor: p.paper,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? p.ink : p.onDoor,
        ),
      ),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: display,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: p.onDoor,
        ),
      ),
    ),
    // Hazır Material yüzeyleri de kağıt olsun; koyu temada okunur kalsın.
    dialogTheme: DialogThemeData(
      backgroundColor: p.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      titleTextStyle: TextStyle(
        fontFamily: display,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: p.ink,
      ),
      contentTextStyle: TextStyle(
        fontFamily: display,
        fontSize: 16,
        color: p.ink,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.ink,
        textStyle: const TextStyle(
          fontFamily: display,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.paper,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontFamily: display, fontSize: 16, color: p.ink),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.paper,
      actionTextColor: p.magnets[0],
      contentTextStyle: TextStyle(
        fontFamily: display,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: p.ink,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.onDoor),
    extensions: [p],
  );
}
