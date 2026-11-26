import 'package:material_ui/material_ui.dart';

import '../../../data/services/settings_service.dart';

/// Uygulamanın açık/koyu/sistem tema tercihini yönetir ve saklar.
class ThemeViewModel extends ChangeNotifier {
  ThemeViewModel({required this._settings});

  final SettingsService _settings;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  /// Kaydedilmiş tercihi okur. Uygulama açılırken bir kez çağrılır.
  Future<void> load() async {
    final saved = await _settings.getThemeMode();
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _settings.setThemeMode(mode.name);
  }
}
