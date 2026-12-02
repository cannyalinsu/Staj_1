import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/repositories/note_repository.dart';
import 'data/repositories/photo_repository.dart';
import 'data/repositories/trip_repository.dart';
import 'data/services/database_service.dart';
import 'data/services/home_widget_service.dart';
import 'data/services/labeling_service.dart';
import 'data/services/location_service.dart';
import 'data/services/photo_service.dart';
import 'data/services/sensor_service.dart';
import 'data/services/share_service.dart';
import 'data/services/speech_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr');
  final db = DatabaseService();
  final trips = LocalTripRepository(db);
  final photos = LocalPhotoRepository(db, PhotoService(), LabelingService());
  // Kayıt sırasında uygulama kapandıysa yarım geziyi kapat.
  await trips.closeDangling();
  // Ana ekran widget'ı: açılışta ve her gezi değişikliğinde tazelenir.
  final homeWidget = HomeWidgetService();
  trips.onChanged = () async => homeWidget.refresh(await trips.trips());
  trips.onChanged!();
  // Silinen gezilerden kalan fotoğraf dosyalarını temizle.
  await photos.cleanOrphans();
  runApp(
    MultiProvider(
      providers: [
        Provider<TripRepository>.value(value: trips),
        Provider<PhotoRepository>.value(value: photos),
        Provider<NoteRepository>.value(value: LocalNoteRepository(db)),
        Provider<SensorService>.value(value: SensorService()),
        Provider<ShareService>.value(value: ShareService()),
        Provider<SpeechService>.value(value: SpeechService()),
        Provider<LocationService>.value(value: LocationService()),
      ],
      child: const GezginApp(),
    ),
  );
}
