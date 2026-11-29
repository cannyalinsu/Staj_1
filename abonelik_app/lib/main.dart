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
import 'data/services/entitlement_service.dart';
import 'data/services/home_widget_service.dart';
import 'data/services/letter_service.dart';
import 'data/services/link_service.dart';
import 'data/services/reminder_service.dart';
import 'data/services/settings_service.dart';
import 'dev/seed.dart';
import 'domain/models/usage_check.dart';
import 'ui/core/view_models/preferences.dart';
import 'utils/region.dart';
import 'ui/core/view_models/pro_status.dart';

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

  // Saat dilimi: hem hatırlatmalar hem de dil/para birimi tahmini için.
  // Konum izni gerekmez.
  String? zone;
  try {
    zone = (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    // Okunamazsa telefonun diline bakılır.
  }

  // Tercihler uygulama açılmadan okunuyor ki tema/dil yanıp sönmesin.
  final preferences = Preferences(
    settings: SettingsService(SharedPreferencesAsync()),
    region: zone == null ? null : regionForTimeZone(zone),
  );
  await preferences.load();

  // Hatırlatmalar yerel saate göre ve seçili dilde zamanlanır.
  // Pro durumu: önbellekten hemen, Google Play'den arka planda.
  final entitlements = PlayEntitlementService(
    prefs: SharedPreferencesAsync(),
    forcePro: const bool.fromEnvironment('PRO'),
  );
  try {
    await entitlements.init();
  } catch (_) {
    // Satın alma kullanılamıyorsa uygulama ücretsiz sürümle açılır.
  }
  final pro = ProStatus(entitlements: entitlements);

  final reminders = LocalReminderService(strings: () => preferences.strings);
  try {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(zone!));
    await reminders.init();
  } catch (_) {
    // Bildirimler kurulamazsa uygulama yine açılsın.
  }

  final repository = SubscriptionRepositoryLocal(
    database: database,
    reminders: reminders,
  );

  final usage = UsageRepositoryLocal(database: database);

  // Geçen ödemelerin yerine sonrakiler zamanlansın; dil değişince de
  // bildirim metinleri yeni dilde yeniden kurulsun. Aylık değer kontrolü
  // hatırlatması, kontrol edilecek abonelik varsa kurulur.
  if (seedEnabled) await seedIfEmpty(repository, preferences);
  Future<void> resync() async {
    await repository.resyncReminders();
    final all = await repository.getAll();
    await reminders.scheduleValueCheck(enabled: all.any(needsUsageCheck));
  }

  unawaited(resync());

  // Ana ekran widget'ı: veri, dil, para birimi ya da Pro değişince güncellenir.
  final homeWidget = HomeWidgetService(
    repository: repository,
    currency: () => preferences.mainCurrency,
    strings: () => preferences.strings,
    isPro: () => pro.isPro,
    triggers: [preferences, pro],
  );
  unawaited(homeWidget.update());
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
        ChangeNotifierProvider.value(value: pro),
        Provider.value(value: homeWidget),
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
