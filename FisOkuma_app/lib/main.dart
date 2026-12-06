import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'data/repositories/ledger.dart';
import 'data/services/auth_service.dart';
import 'data/services/cloud_init.dart';
import 'data/services/db_setup.dart';
import 'data/services/pdf_service.dart' show clearShared;
import 'data/services/reminder_service.dart';
import 'data/services/scan_service.dart';
import 'data/services/sqlite_store.dart';
import 'data/services/update_check.dart';
import 'ui/app.dart';
import 'ui/core/error_handling.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  setupDatabase();
  final auth = await tryCloud(initCloud, AuthService.new);
  final ledger = Ledger(await SqliteStore.open(), auth);
  await ledger.start();
  // Ay sonu ve KDV son günü hatırlatmaları; uygulama öne geldikçe sayılar tazelenir.
  // Web paneli masada açık kalır; hatırlatmalar telefonda.
  if (!kIsWeb) {
    final reminders = ReminderScheduler(ledger, LocalReminders());
    AppLifecycleListener(onResume: reminders.sync);
  }
  final scan = ScanService();
  clearShared();
  // Kayda bağlanmamış görüntüleri temizle (yalnız yerel kipte). Bulut kipinde görsel, sunucu kabul edince
  // telefondan silinir; kalan dosya buluta ulaşmamış olabilir, silinmez.
  if (!ledger.cloud) scan.sweep({for (final d in ledger.docs) ?d.imagePath});
  // Zorunlu güncelleme denetimi açılışı bekletmez; sonuç gelince gerekiyorsa ekran değişir.
  final update = ValueNotifier(false);
  // Web her açılışta son sürümü yükler.
  if (auth != null && !kIsWeb) {
    PackageInfo.fromPlatform()
        .then((i) => checkUpdate(int.tryParse(i.buildNumber) ?? 0))
        .then((v) => update.value = v, onError: (Object _) {});
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ledger),
        Provider.value(value: scan),
        Provider<AuthService?>.value(value: auth),
      ],
      child: MizanApp(update: update),
    ),
  );
}
