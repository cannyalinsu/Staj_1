import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';

import '../../../data/services/settings_service.dart';
import '../../../l10n/app_strings.dart';
import '../../../utils/region.dart';

/// Uygulama geneli tercihler: tema, dil ve ana para birimi.
class Preferences extends ChangeNotifier {
  Preferences({required this._settings, this._deviceLocale, this.region});

  final SettingsService _settings;
  final Locale? _deviceLocale;

  /// Saat diliminden bulunan ülke kodu (ör. 'TR'); bilinmiyorsa `null`.
  final String? region;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  String? _language;

  /// Seçilen dil ('tr', 'en', 'de'); telefonun dili kullanılıyorsa `null`.
  String? get language => _language;

  String _mainCurrency = 'EUR';
  String get mainCurrency => _mainCurrency;

  Locale get _device => _deviceLocale ?? PlatformDispatcher.instance.locale;

  /// Uygulamanın gerçekte kullandığı dil: seçilen dil; seçilmediyse
  /// bulunulan ülkenin dili; o da yoksa telefonun dili; desteklenmiyorsa
  /// İngilizce.
  Locale get locale {
    final code = _language ?? languageForRegion(region) ?? _device.languageCode;
    return AppStrings.supportedLocales.firstWhere(
      (l) => l.languageCode == code,
      orElse: () => const Locale('en'),
    );
  }

  AppStrings get strings => AppStrings.forLocale(locale);

  /// Kaydedilmiş tercihleri okur. Uygulama açılırken bir kez çağrılır.
  Future<void> load() async {
    final theme = await _settings.getThemeMode();
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == theme,
      orElse: () => ThemeMode.system,
    );
    _language = await _settings.getLanguage();
    _mainCurrency =
        await _settings.getMainCurrency() ??
        defaultCurrencyFor(_device, region: region);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _settings.setThemeMode(mode.name);
  }

  Future<void> setLanguage(String? language) async {
    if (language == _language) return;
    _language = language;
    notifyListeners();
    await _settings.setLanguage(language);
  }

  Future<void> setMainCurrency(String currency) async {
    if (currency == _mainCurrency) return;
    _mainCurrency = currency;
    notifyListeners();
    await _settings.setMainCurrency(currency);
  }

  /// Bulunulan ülkeye (yoksa telefonun bölge ayarına) göre ilk para
  /// birimi tahmini.
  static String defaultCurrencyFor(Locale locale, {String? region}) {
    const byCountry = {
      'TR': 'TRY',
      'US': 'USD',
      'GB': 'GBP',
      'CH': 'CHF',
      'PL': 'PLN',
      'SE': 'SEK',
      'NO': 'NOK',
      'DK': 'DKK',
      'CZ': 'CZK',
      'HU': 'HUF',
      'RO': 'RON',
    };
    // Bölge biliniyorsa telefonun ayarından önce gelir; listede yoksa
    // (Almanya, Avusturya...) euro.
    if (region != null) return byCountry[region] ?? 'EUR';
    final byCountryCode = byCountry[locale.countryCode?.toUpperCase()];
    if (byCountryCode != null) return byCountryCode;
    if (locale.languageCode == 'tr') return 'TRY';
    return 'EUR';
  }
}
