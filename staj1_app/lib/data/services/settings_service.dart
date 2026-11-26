import 'package:shared_preferences/shared_preferences.dart';

/// Küçük kullanıcı ayarlarını (tema gibi) cihazda saklar.
class SettingsService {
  SettingsService(this._prefs);

  static const _themeModeKey = 'theme_mode';
  static const _paperStyleKey = 'paper_style';

  final SharedPreferencesAsync _prefs;

  /// 'light', 'dark' veya 'system'. Kayıt yoksa `null`.
  Future<String?> getThemeMode() => _prefs.getString(_themeModeKey);

  Future<void> setThemeMode(String value) =>
      _prefs.setString(_themeModeKey, value);

  /// Son seçilen kağıt türü ('lined', 'grid', 'blank'). Kayıt yoksa `null`.
  Future<String?> getPaperStyle() => _prefs.getString(_paperStyleKey);

  Future<void> setPaperStyle(String value) =>
      _prefs.setString(_paperStyleKey, value);
}
