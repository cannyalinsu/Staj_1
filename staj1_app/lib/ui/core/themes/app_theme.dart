import 'package:material_ui/material_ui.dart';

/// Uygulamanın renkleri ve genel görünümü.
///
/// Tüm renkler tek bir "tohum" renkten (seed) Material 3 tarafından
/// üretilir; rengi değiştirmek için sadece [_seed]'i değiştirmek yeterli.
abstract final class AppTheme {
  static const _seed = Color(0xFFE8A317); // sıcak bir kehribar / not kağıdı sarısı

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: colorScheme,
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainerHigh,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
