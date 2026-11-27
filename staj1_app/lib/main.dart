import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app.dart';
import 'data/repositories/folder_repository.dart';
import 'data/repositories/folder_repository_local.dart';
import 'data/repositories/note_repository.dart';
import 'data/repositories/note_repository_local.dart';
import 'data/services/backup_service.dart';
import 'data/services/database_service.dart';
import 'data/services/image_picker_service.dart';
import 'data/services/image_storage_service.dart';
import 'data/services/note_export_service.dart';
import 'data/services/pdf_picker_service.dart';
import 'data/services/pdf_renderer_service.dart';
import 'data/services/reminder_service.dart';
import 'data/services/settings_service.dart';
import 'ui/core/view_models/paper_preference.dart';
import 'ui/core/view_models/theme_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Servisler: veritabanı, fotoğraf klasörü ve ayarlar.
  final database = DatabaseService();
  await database.open();
  final imageStorage = ImageStorageService();
  await imageStorage.init();
  final pdfStorage = PdfStorageService();
  await pdfStorage.init();
  final settings = SettingsService(SharedPreferencesAsync());

  // Hatırlatıcılar: bildirimler yerel saate göre zamanlanır.
  final reminders = LocalReminderService();
  try {
    tzdata.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
    await reminders.init();
  } catch (_) {
    // Bildirimler kurulamazsa uygulama yine açılsın.
  }

  final noteRepository = NoteRepositoryLocal(
    database: database,
    reminders: reminders,
  );
  final folderRepository = FolderRepositoryLocal(database: database);

  // Hiçbir nota ait olmayan fotoğraf ve PDF dosyalarını arka planda temizle
  // (silinen notlardan / kaldırılan eklerden kalanlar).
  // 30 günü dolan çöp notlarını kalıcı sil; ardından artık dosyaları temizle
  // (silme sonrası dosya listesi değiştiği için sırayla yapılır).
  unawaited(
    noteRepository.purgeExpiredTrash().then((_) async {
      await imageStorage.deleteUnused(await noteRepository.getAllImageNames());
      await pdfStorage.deleteUnused(await noteRepository.getAllPdfNames());
    }),
  );

  // Tema tercihi uygulama açılmadan okunuyor ki ekran yanıp sönmesin.
  final themeViewModel = ThemeViewModel(settings: settings);
  await themeViewModel.load();
  final paperPreference = PaperPreference(settings: settings);
  await paperPreference.load();

  runApp(
    // Repository'ler ve servisler tüm uygulamaya buradan dağıtılıyor
    // (dependency injection).
    MultiProvider(
      providers: [
        ChangeNotifierProvider<NoteRepository>.value(value: noteRepository),
        ChangeNotifierProvider<FolderRepository>.value(value: folderRepository),
        Provider.value(value: imageStorage),
        Provider(
          create: (_) => BackupService(
            notes: noteRepository,
            folders: folderRepository,
            images: imageStorage,
            pdfs: pdfStorage,
          ),
        ),
        Provider(create: (_) => ImagePickerService()),
        Provider(create: (_) => NoteExportService(images: imageStorage)),
        Provider.value(value: pdfStorage),
        Provider(create: (_) => PdfPickerService()),
        Provider(create: (_) => PdfRendererService()),
        ChangeNotifierProvider.value(value: themeViewModel),
        Provider.value(value: paperPreference),
        Provider<ReminderService>.value(value: reminders),
      ],
      child: NotesApp(
        noteOpenRequests: reminders.taps,
        initialNoteId: reminders.launchedNoteId,
      ),
    ),
  );
}
