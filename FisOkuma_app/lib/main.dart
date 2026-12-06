import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/repositories/ledger.dart';
import 'data/services/scan_service.dart';
import 'data/services/sqlite_store.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ledger = Ledger(await SqliteStore.open());
  await ledger.load();
  final scan = ScanService();
  // Kayda bağlanmamış görüntüleri temizle.
  scan.sweep({for (final d in ledger.docs) ?d.imagePath});
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ledger),
        Provider.value(value: scan),
      ],
      child: const MizanApp(),
    ),
  );
}
