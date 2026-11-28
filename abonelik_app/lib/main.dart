import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app.dart';
import 'data/repositories/subscription_repository.dart';
import 'data/repositories/subscription_repository_local.dart';
import 'data/repositories/usage_repository.dart';
import 'data/services/backup_service.dart';
import 'data/services/database_service.dart';
import 'data/services/letter_service.dart';
import 'data/services/link_service.dart';
import 'data/services/reminder_service.dart';
import 'data/services/settings_service.dart';
import 'dev/seed.dart';
import 'domain/models/usage_check.dart';
import 'ui/core/view_models/preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();

  // Yazı tiplerinin (OFL) lisansları "Lisanslar" sayfasında görünsün.
  LicenseRegistry.addLicense(() async* {
    for (final font in ['SpaceGrotesk', 'JetBrainsMono']) {
      final text = await rootBundle.loadString('assets/licenses/OFL-.txt');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });

  final database = DatabaseService();
  await database.open();

  // Tercihler uygulama açılmadan okunuyor ki tema/dil yanıp sönmesin.
  final preferences = Preferences(
    settings: SettingsService(SharedPreferencesAsync()),
  );
  await preferences.load();

  // Hatırlatmalar yerel saate göre ve seçili dilde zamanlanır.
  final reminders = LocalReminderService(strings: () => preferences.strings);
  try {
    tzdata.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
    await reminders.init();
  } catch (_) {
    // Bildirimler kurulamazsa uygulama yine açılsın.
  }

  final repository = SubscriptionRepositoryLocal(
    database: database,
    reminders: reminders,
  );

  // Geçen ödemelerin yerine sonrakiler zamanlansın; dil değişince de
  // bildirim metinleri yeni dilde yeniden kurulsun.
  final usage = UsageRepositoryLocal(database: database);

  // Geçen ödemelerin yerine sonrakiler zamanlansın; dil değişince de
  // bildirim metinleri yeni dilde yeniden kurulsun. Aylık değer kontrolü
  // hatırlatması, kontrol edilecek abonelik varsa kurulur.
  if (seedEnabled) await seedIfEmpty(repository);
  Future<void> resync() async {
    await repository.resyncReminders();
    final all = await repository.getAll();
    await reminders.scheduleValueCheck(enabled: all.any(needsUsageCheck));
  }

  unawaited(resync());
  var locale = preferences.locale;
  preferences.addListener(() {
    if (preferences.locale == locale) return;
    locale = preferences.locale;
    unawaited(resync());
  });

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SubscriptionRepository>.value(value: repository),
        ChangeNotifierProvider<UsageRepository>.value(value: usage),
        ChangeNotifierProvider.value(value: preferences),
        Provider<ReminderService>.value(value: reminders),
        Provider<LinkService>(create: (_) => UrlLauncherLinkService()),
        Provider(create: (_) => LetterService()),
        Provider(create: (_) => BackupService(repository: repository)),
      ],
      child: SubtrackApp(
        openRequests: reminders.taps,
        initialId: reminders.launchedSubscriptionId,
      ),
    ),
  );
}
