import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/repositories/photo_repository.dart';
import 'data/repositories/trip_repository.dart';
import 'data/services/database_service.dart';
import 'data/services/labeling_service.dart';
import 'data/services/location_service.dart';
import 'data/services/photo_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr');
  final db = DatabaseService();
  final trips = LocalTripRepository(db);
  final photos = LocalPhotoRepository(db, PhotoService(), LabelingService());
  // Kayıt sırasında uygulama kapandıysa yarım geziyi kapat.
  await trips.closeDangling();
  // Silinen gezilerden kalan fotoğraf dosyalarını temizle.
  await photos.cleanOrphans();
  runApp(
    MultiProvider(
      providers: [
        Provider<TripRepository>.value(value: trips),
        Provider<PhotoRepository>.value(value: photos),
        Provider<LocationService>.value(value: LocationService()),
      ],
      child: const GezginApp(),
    ),
  );
}
