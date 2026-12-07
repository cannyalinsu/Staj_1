import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'data/repositories/ledger.dart';
import 'data/services/api_auth.dart';
import 'data/services/api_client.dart';
import 'data/services/api_store.dart';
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
  installErrorHandlers(userMessage: (e) => e is ApiException ? e.message : null);
  setupDatabase();
  // MIZAN_API verildiyse hesaplar Mizan sunucusunda; verilmediyse Firebase.
  // Web'de jeton kalıcı saklanmaz (tarayıcı deposu betiklere açık): her açılışta giriş istenir.
  final api = apiBaseUrl.isEmpty ? null : ApiClient(apiBaseUrl, kIsWeb ? MemorySessionVault() : SecureSessionVault());
  await api?.restore();
  final auth = api != null ? ApiAuth(api) : await tryCloud<AuthService>(initCloud, FirebaseAuthService.new);
  final local = await SqliteStore.open();
  final ledger = Ledger(local, auth, cloudStore: api == null ? null : (u) => ApiStore(api, local, u.uid));
  // Oturum başka cihazdan kapatıldıysa (çıkış, şifre değişikliği) bu cihaz da yerel kipe döner.
  // Gönderilmemiş değişiklik silinmez; aynı hesapla yeniden girilince gönderilir.
  api?.onSessionLost = () async {
    final n = await ledger.sessionLost();
    if (n > 0) {
      messengerKey.currentState?.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('Oturumun kapandı. Gönderilmemiş $n değişiklik telefonda saklandı; aynı hesapla girince gönderilir.'),
      ));
    }
  };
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
  if (!ledger.cloud) scan.sweep(ledger.keptImages);
  // Zorunlu güncelleme denetimi açılışı bekletmez; sonuç gelince gerekiyorsa ekran değişir.
  final update = ValueNotifier(false);
  // Web her açılışta son sürümü yükler.
  if (auth is FirebaseAuthService && !kIsWeb) {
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
