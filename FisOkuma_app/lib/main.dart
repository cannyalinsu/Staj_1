import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/repositories/ledger.dart';
import 'data/services/auth_service.dart';
import 'data/services/pdf_service.dart' show clearShared;
import 'data/services/scan_service.dart';
import 'data/services/sqlite_store.dart';
import 'ui/app.dart';
import 'ui/core/error_handling.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  final auth = await tryCloud(Firebase.initializeApp, AuthService.new);
  final ledger = Ledger(await SqliteStore.open(), auth);
  await ledger.start();
  final scan = ScanService();
  clearShared();
  // Kayda bağlanmamış görüntüleri temizle. Bulut kipinde görseller buluta yüklenince telefondan silinir;
  // kalanlar (eski sürüm kopyaları, yüklenemeyenler) bulut belgesinde yolu tutulmadığından sahipsizdir.
  scan.sweep({for (final d in ledger.docs) ?d.imagePath});
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ledger),
        Provider.value(value: scan),
        Provider<AuthService?>.value(value: auth),
      ],
      child: const MizanApp(),
    ),
  );
}
