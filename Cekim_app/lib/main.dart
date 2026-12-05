import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/repositories/plan_repository.dart';
import 'data/services/database_service.dart';
import 'data/services/wifi_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        Provider<PlanRepository>.value(value: LocalPlanRepository(DatabaseService())),
        Provider<WifiService>.value(value: WifiService()),
      ],
      child: const CekimApp(),
    ),
  );
}
