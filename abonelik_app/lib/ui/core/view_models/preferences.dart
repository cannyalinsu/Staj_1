import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';

import '../../../data/services/settings_service.dart';
import '../../../l10n/app_strings.dart';

/// Uygulama geneli tercihler: tema, dil ve ana para birimi.
class Preferences extends ChangeNotifier {
  Preferences({required this._settings, this._deviceLocale});

  final SettingsService _settings;
  final Locale? _deviceLocale;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  String? _language;

  /// Seçilen dil ('tr', 'en', 'de'); telefonun dili kullanılıyorsa `null`.
  String? get language => _language;

  String _mainCurrency = 'EUR';
  String get mainCurrency => _mainCurrency;

  Locale get _device => _deviceLocale ?? PlatformDispatcher.instance.locale;

  /// Uygulamanın gerçekte kullandığı dil.
  Locale get locale {
    final code = _language ?? _device.languageCode;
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
        await _settings.getMainCurrency() ?? defaultCurrencyFor(_device);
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

  /// Telefonun bölgesine göre ilk para birimi tahmini.
  static String defaultCurrencyFor(Locale locale) {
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
    final byCountryCode = byCountry[locale.countryCode?.toUpperCase()];
    if (byCountryCode != null) return byCountryCode;
    if (locale.languageCode == 'tr') return 'TRY';
    return 'EUR';
  }
}
