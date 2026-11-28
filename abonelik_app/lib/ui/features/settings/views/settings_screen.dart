import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/reminder_service.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/preferences.dart';

/// Tema, dil, ana para birimi ve bildirim izni.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _languages = {'tr': 'Türkçe', 'en': 'English', 'de': 'Deutsch'};

  /// "EUR €"; sembol kodla aynıysa (CHF) sadece kod.
  static String _currencyLabel(String code, String locale) {
    final symbol = NumberFormat.simpleCurrency(
      locale: locale,
      name: code,
    ).currencySymbol;
    return symbol == code ? code : '$code  $symbol';
  }

  Future<void> _askPermission(BuildContext context) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final granted = await context.read<ReminderService>().requestPermission();
    if (!granted) {
      messenger.showSnackBar(SnackBar(content: Text(s.notificationsDenied)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final prefs = context.watch<Preferences>();
    final palette = SubPalette.of(context);
    final text = Theme.of(context).textTheme;

    Widget label(String value) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
      child: Text(s.upper(value), style: text.labelMedium),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          label(s.theme),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (mode, name) in [
                  (ThemeMode.system, s.themeSystem),
                  (ThemeMode.light, s.themeLight),
                  (ThemeMode.dark, s.themeDark),
                ])
                  ChoiceChip(
                    label: Text(name),
                    selected: prefs.themeMode == mode,
                    onSelected: (_) => prefs.setThemeMode(mode),
                  ),
              ],
            ),
          ),
          label(s.language),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(s.languageSystem),
                  selected: prefs.language == null,
                  onSelected: (_) => prefs.setLanguage(null),
                ),
                for (final e in _languages.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: prefs.language == e.key,
                    onSelected: (_) => prefs.setLanguage(e.key),
                  ),
              ],
            ),
          ),
          label(s.mainCurrency),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final code in supportedCurrencies)
                  ChoiceChip(
                    label: Text(_currencyLabel(code, s.localeName)),
                    selected: prefs.mainCurrency == code,
                    onSelected: (_) => prefs.setMainCurrency(code),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Text(
              s.mainCurrencyHelp,
              style: text.bodySmall?.copyWith(color: palette.inkMuted),
            ),
          ),
          label(s.notifications),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: const Icon(Icons.notifications_outlined),
            title: Text(s.notificationsAllow),
            onTap: () => _askPermission(context),
          ),
        ],
      ),
    );
  }
}
