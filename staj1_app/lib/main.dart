import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/repositories/folder_repository.dart';
import 'data/repositories/folder_repository_local.dart';
import 'data/repositories/note_repository.dart';
import 'data/repositories/note_repository_local.dart';
import 'data/services/database_service.dart';
import 'data/services/settings_service.dart';
import 'ui/core/view_models/paper_preference.dart';
import 'ui/core/view_models/theme_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Servisler: veritabanı ve ayarlar.
  final database = DatabaseService();
  await database.open();
  final settings = SettingsService(SharedPreferencesAsync());

  // Tema tercihi uygulama açılmadan okunuyor ki ekran yanıp sönmesin.
  final themeViewModel = ThemeViewModel(settings: settings);
  await themeViewModel.load();
  final paperPreference = PaperPreference(settings: settings);
  await paperPreference.load();

  runApp(
    // Repository'ler tüm uygulamaya buradan dağıtılıyor (dependency injection).
    MultiProvider(
      providers: [
        ChangeNotifierProvider<NoteRepository>(
          create: (_) => NoteRepositoryLocal(database: database),
        ),
        ChangeNotifierProvider<FolderRepository>(
          create: (_) => FolderRepositoryLocal(database: database),
        ),
        ChangeNotifierProvider.value(value: themeViewModel),
        Provider.value(value: paperPreference),
      ],
      child: const NotesApp(),
    ),
  );
}
