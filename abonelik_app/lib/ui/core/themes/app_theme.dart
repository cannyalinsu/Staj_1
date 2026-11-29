import 'package:material_ui/material_ui.dart';

/// Subtrack'in görünümü: neo-brütalist + termal fiş.
///
/// Kalın çerçeve, bulanıksız ofset gölge, köşe yuvarlama yok. Az ama net
/// renk: limon = kazanç ve ana eylem, turuncu = uyarı, kırmızı = iptal
/// damgası. Başlıklar Space Grotesk, rakamlar ve etiketler JetBrains Mono.
abstract final class AppTheme {
  static const sans = 'SpaceGrotesk';
  static const mono = 'JetBrainsMono';

  static ThemeData get light => _build(SubPalette.light, Brightness.light);
  static ThemeData get dark => _build(SubPalette.dark, Brightness.dark);

  /// Değişken yazı tipinde kalınlık eksenini de ayarlar (yalnız
  /// `fontWeight` değişken yazı tipini kalınlaştırmaz).
  static TextStyle weight(TextStyle style, FontWeight weight) => style.copyWith(
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
  );

  /// Etiket/rakam stili: JetBrains Mono, kalın.
  static TextStyle monoStyle(
    BuildContext context, {
    double size = 12,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
  }) => weight(
    TextStyle(
      fontFamily: mono,
      // ₺ gibi fontta olmayan karakterler sistem fontundan gelir.
      fontFamilyFallback: const ['Roboto'],
      fontSize: size,
      color: color ?? SubPalette.of(context).ink,
      letterSpacing: 0.4,
      height: 1.3,
    ),
    fontWeight,
  );

  static ThemeData _build(SubPalette p, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.ink,
      onSecondary: p.ground,
      error: p.stamp,
      onError: Colors.white,
      surface: p.ground,
      onSurface: p.ink,
      onSurfaceVariant: p.inkMuted,
      surfaceContainerLowest: p.paper,
      surfaceContainerLow: p.paper,
      surfaceContainer: p.paper,
      surfaceContainerHigh: p.paper,
      surfaceContainerHighest: p.paper,
      outline: p.edge,
      outlineVariant: p.inkMuted,
    );
    final base = ThemeData(
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: sans,
      scaffoldBackgroundColor: p.ground,
      extensions: [p],
    );

    TextStyle? w(TextStyle? s, FontWeight fw) =>
        s == null ? null : weight(s, fw);
    final t = base.textTheme;
    final textTheme = t
        .copyWith(
          displayMedium: w(
            t.displayMedium,
            FontWeight.w700,
          )?.copyWith(letterSpacing: -2, height: 1),
          displaySmall: w(
            t.displaySmall,
            FontWeight.w700,
          )?.copyWith(letterSpacing: -1.5, height: 1.05),
          headlineSmall: w(
            t.headlineSmall,
            FontWeight.w700,
          )?.copyWith(letterSpacing: -0.5),
          titleLarge: w(t.titleLarge, FontWeight.w700),
          titleMedium: w(t.titleMedium, FontWeight.w700),
          titleSmall: w(t.titleSmall, FontWeight.w700),
          bodyLarge: w(t.bodyLarge, FontWeight.w500),
          bodyMedium: w(t.bodyMedium, FontWeight.w500),
          bodySmall: w(t.bodySmall, FontWeight.w500),
          labelLarge: w(t.labelLarge, FontWeight.w700),
          labelMedium: w(t.labelMedium, FontWeight.w700),
          labelSmall: w(t.labelSmall, FontWeight.w700),
        )
        .apply(bodyColor: p.ink, displayColor: p.ink);

    final edge = BorderSide(color: p.edge, width: Brutal.border);
    const square = RoundedRectangleBorder();
    OutlineInputBorder box(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: color, width: width),
    );
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: p.ground,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: p.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.paper,
        floatingLabelStyle: TextStyle(color: p.ink),
        border: box(p.edge, Brutal.border),
        enabledBorder: box(p.edge, Brutal.border),
        focusedBorder: box(p.edge, 3.5),
        errorBorder: box(p.stamp, Brutal.border),
        focusedErrorBorder: box(p.stamp, 3.5),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.ink,
        selectionHandleColor: p.ink,
        selectionColor: p.accent.withValues(alpha: 0.6),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.paper,
        selectedColor: p.ink,
        side: edge,
        shape: square,
        labelStyle: textTheme.labelLarge?.copyWith(color: p.ink),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(color: p.accent),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      ),
      dividerTheme: DividerThemeData(color: p.edge, thickness: 2, space: 2),
      dialogTheme: DialogThemeData(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: p.edge, width: 3),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: p.ink),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        shape: Border(top: BorderSide(color: p.edge, width: 3)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.ink,
          shape: square,
          textStyle: textTheme.labelLarge,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.ink,
        selectedColor: p.onAccent,
        selectedTileColor: p.accent,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: p.edge, width: 3),
        ),
        todayBorder: BorderSide(color: p.edge, width: 2),
        dayShape: const WidgetStatePropertyAll(square),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accent : null,
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onAccent : p.ink,
        ),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: p.ink),
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: p.ink),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.ink,
        contentTextStyle: TextStyle(color: p.ground, fontFamily: sans),
        behavior: SnackBarBehavior.floating,
        shape: square,
      ),
    );
  }
}

/// Brütalist ölçüler.
abstract final class Brutal {
  static const border = 2.5;
  static const shadow = 4.0;
  static const heroShadow = 6.0;
}

/// Uygulamanın renkleri. Widget'larda renk kodu yazılmaz;
/// `SubPalette.of(context)` kullanılır.
class SubPalette extends ThemeExtension<SubPalette> {
  const SubPalette({
    required this.ground,
    required this.paper,
    required this.ink,
    required this.inkMuted,
    required this.edge,
    required this.accent,
    required this.onAccent,
    required this.warn,
    required this.stamp,
    required this.tiles,
  });

  /// Sayfa zemini.
  final Color ground;

  /// Kart ve fiş kağıdı.
  final Color paper;
  final Color ink;
  final Color inkMuted;

  /// Çerçeve ve sert gölge rengi.
  final Color edge;

  /// Kazanç ve ana eylem (limon).
  final Color accent;
  final Color onAccent;

  /// Uyarı (son iptal günü, iptal düğmesi).
  final Color warn;

  /// "İPTAL EDİLDİ" damgası.
  final Color stamp;

  /// Abonelik karolarının renkleri ([Subscription.colorIndex]). Hepsi
  /// açık tonlu; üstlerindeki yazı her zaman [onColor].
  final List<Color> tiles;

  static SubPalette of(BuildContext context) =>
      Theme.of(context).extension<SubPalette>()!;

  Color tile(int index) => tiles[index % tiles.length];

  /// Renkli kutuların (limon, turuncu, karolar) üstündeki yazı rengi;
  /// temadan bağımsız.
  static const onColor = Color(0xFF111111);

  /// Kırmızı (damga) zemin üstündeki yazı; siyah yeterli kontrast vermez.
  static const onStamp = Color(0xFFFFFFFF);

  static const _tiles = [
    Color(0xFFFF6B6B),
    Color(0xFFFFD23F),
    Color(0xFF7CC4FF),
    Color(0xFFFF9ECF),
    Color(0xFFA98BFF),
    Color(0xFF5FD3A8),
    Color(0xFFFFB86B),
    Color(0xFFC9C5BB),
  ];

  static const light = SubPalette(
    ground: Color(0xFFECEAE4),
    paper: Color(0xFFFFFFFF),
    ink: Color(0xFF111111),
    inkMuted: Color(0xFF4A4A4A),
    edge: Color(0xFF111111),
    accent: Color(0xFFC6F432),
    onAccent: Color(0xFF111111),
    warn: Color(0xFFFF8A4C),
    stamp: Color(0xFFD63A1E),
    tiles: _tiles,
  );

  /// Koyu temada çerçeve ve gölge açık renk olur; brütalist karakter korunur.
  static const dark = SubPalette(
    ground: Color(0xFF141414),
    paper: Color(0xFF222222),
    ink: Color(0xFFF2F0EA),
    inkMuted: Color(0xFFB4B1A8),
    edge: Color(0xFFF2F0EA),
    accent: Color(0xFFC6F432),
    onAccent: Color(0xFF111111),
    warn: Color(0xFFFF8A4C),
    stamp: Color(0xFFFF6A4D),
    tiles: _tiles,
  );

  @override
  SubPalette copyWith() => this;

  @override
  SubPalette lerp(SubPalette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return SubPalette(
      ground: c(ground, other.ground),
      paper: c(paper, other.paper),
      ink: c(ink, other.ink),
      inkMuted: c(inkMuted, other.inkMuted),
      edge: c(edge, other.edge),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      warn: c(warn, other.warn),
      stamp: c(stamp, other.stamp),
      tiles: [
        for (var i = 0; i < tiles.length; i++) c(tiles[i], other.tiles[i]),
      ],
    );
  }
}
