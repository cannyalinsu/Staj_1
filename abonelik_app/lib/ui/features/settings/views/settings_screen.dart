import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/reminder_service.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/preferences.dart';
import '../../../core/widgets/brutal.dart';
import '../../../../utils/money.dart';

/// Tema, dil, ana para birimi ve bildirim izni.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _languages = {'tr': 'Türkçe', 'en': 'English', 'de': 'Deutsch'};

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
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;

    Widget label(String value) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: MonoLabel(value),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 24, 32),
        children: [
          label(s.theme),
          ChoiceGroup(
            options: [
              for (final (mode, name) in [
                (ThemeMode.system, s.themeSystem),
                (ThemeMode.light, s.themeLight),
                (ThemeMode.dark, s.themeDark),
              ])
                ChoiceOption(
                  label: name,
                  selected: prefs.themeMode == mode,
                  onTap: () => prefs.setThemeMode(mode),
                ),
            ],
          ),
          label(s.language),
          ChoiceGroup(
            options: [
              ChoiceOption(
                label: s.languageSystem,
                selected: prefs.language == null,
                onTap: () => prefs.setLanguage(null),
              ),
              for (final e in _languages.entries)
                ChoiceOption(
                  label: e.value,
                  selected: prefs.language == e.key,
                  onTap: () => prefs.setLanguage(e.key),
                ),
            ],
          ),
          label(s.mainCurrency),
          ChoiceGroup(
            options: [
              for (final code in supportedCurrencies)
                ChoiceOption(
                  label: '$code ${currencySymbol(code, s.localeName)}'.trim(),
                  selected: prefs.mainCurrency == code,
                  onTap: () => prefs.setMainCurrency(code),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            s.mainCurrencyHelp,
            style: text.bodySmall?.copyWith(color: p.inkMuted),
          ),
          label(s.notifications),
          BrutalButton(
            label: s.notificationsAllow,
            icon: Icons.notifications_none_sharp,
            color: p.paper,
            onPressed: () => _askPermission(context),
          ),
        ],
      ),
    );
  }
}
