import 'package:go_router/go_router.dart';

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/services/backup_service.dart';
import '../../../../data/services/home_widget_service.dart';
import '../../../../data/services/reminder_service.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/preferences.dart';
import '../../../core/view_models/pro_status.dart';
import '../../../core/widgets/brutal.dart';
import '../../../../routing/routes.dart';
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

  /// Widget'ı ana ekrana ekletir; başlatıcı desteklemiyorsa nasıl
  /// ekleneceğini söyler.
  Future<void> _pinWidget(BuildContext context) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await context.read<HomeWidgetService>().pin()) {
      messenger.showSnackBar(SnackBar(content: Text(s.widgetHint)));
    }
  }

  Future<void> _export(BuildContext context) async {
    if (!requirePro(context)) return;
    final path = await context.read<BackupService>().exportToFile(
      DateTime.now(),
    );
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], subject: 'Subtrack'),
    );
  }

  /// Yedek dosyasını seçtirir, kaç kayıt ekleneceğini sorar ve ekler.
  Future<void> _import(BuildContext context) async {
    if (!requirePro(context)) return;
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final backup = context.read<BackupService>();
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) return;
    final bytes = <int>[];
    await for (final chunk in picked.first.readAsByteStream()) {
      bytes.addAll(chunk);
    }
    final List<Subscription> items;
    try {
      items = backup.decode(utf8.decode(bytes));
    } catch (_) {
      // Bozuk ya da başka bir JSON: kayıt eklenmez.
      messenger.showSnackBar(SnackBar(content: Text(s.importFailed)));
      return;
    }
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.importConfirmTitle),
        content: Text(s.importConfirmBody(items.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.backupImport),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final count = await backup.restore(items);
    messenger.showSnackBar(SnackBar(content: Text(s.importDone(count))));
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
          const SizedBox(height: 8),
          _ProCard(isPro: context.watch<ProStatus>().isPro),
          const SizedBox(height: 16),
          BrutalButton(
            label: s.addWidget,
            icon: Icons.widgets_outlined,
            color: p.paper,
            height: 48,
            onPressed: () => _pinWidget(context),
          ),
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
          label(s.backupSection),
          BrutalButton(
            label: s.backupExport,
            icon: Icons.save_alt_sharp,
            color: p.paper,
            onPressed: () => _export(context),
          ),
          const SizedBox(height: 16),
          BrutalButton(
            label: s.backupImport,
            icon: Icons.restore_sharp,
            color: p.paper,
            onPressed: () => _import(context),
          ),
          const SizedBox(height: 10),
          Text(
            s.backupHint,
            style: text.bodySmall?.copyWith(color: p.inkMuted),
          ),
        ],
      ),
    );
  }
}

/// Ayarların başındaki Pro kutusu: Pro ise teşekkür, değilse Pro ekranı.
class _ProCard extends StatelessWidget {
  const _ProCard({required this.isPro});

  final bool isPro;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return BrutalBox(
      color: p.accent,
      onTap: () => context.push(Routes.pro),
      semanticLabel: isPro ? s.youArePro : s.seePro,
      child: Row(
        children: [
          Text(
            'PRO',
            style: text.headlineSmall?.copyWith(color: SubPalette.onColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              isPro ? s.youArePro : s.proTagline,
              style: text.titleSmall?.copyWith(color: SubPalette.onColor),
            ),
          ),
          const Icon(Icons.arrow_forward_sharp, color: SubPalette.onColor),
        ],
      ),
    );
  }
}
