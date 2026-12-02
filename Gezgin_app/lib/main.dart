import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/repositories/trip_repository.dart';
import 'data/services/database_service.dart';
import 'data/services/location_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr');
  final trips = LocalTripRepository(DatabaseService());
  // Kayıt sırasında uygulama kapandıysa yarım geziyi kapat.
  await trips.closeDangling();
  runApp(
    MultiProvider(
      providers: [
        Provider<TripRepository>.value(value: trips),
        Provider<LocationService>.value(value: LocationService()),
      ],
      child: const GezginApp(),
    ),
  );
}
