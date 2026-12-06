import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'data/repositories/ledger.dart';
import 'data/services/auth_service.dart';
import 'data/services/cloud_init.dart';
import 'data/services/pdf_service.dart' show clearShared;
import 'data/services/scan_service.dart';
import 'data/services/sqlite_store.dart';
import 'data/services/update_check.dart';
import 'ui/app.dart';
import 'ui/core/error_handling.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  final auth = await tryCloud(initCloud, AuthService.new);
  final ledger = Ledger(await SqliteStore.open(), auth);
  await ledger.start();
  final scan = ScanService();
  clearShared();
  // Kayda bağlanmamış görüntüleri temizle. Bulut kipinde görseller buluta yüklenince telefondan silinir;
  // kalanlar (eski sürüm kopyaları, yüklenemeyenler) bulut belgesinde yolu tutulmadığından sahipsizdir.
  scan.sweep({for (final d in ledger.docs) ?d.imagePath});
  // Zorunlu güncelleme denetimi açılışı bekletmez; sonuç gelince gerekiyorsa ekran değişir.
  final update = ValueNotifier(false);
  if (auth != null) {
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
