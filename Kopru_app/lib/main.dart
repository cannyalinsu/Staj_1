import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/services/windows_notifier.dart';
import 'data/services/windows_tray.dart';
import 'ui/core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }
  if (Platform.isWindows) {
    final tray = WindowsTray.instance;
    await tray.init();
    tray.onFirstHide = () => WindowsNotifier(shareAppTray: true).show(
      'Köprü arka planda çalışıyor',
      'Telefon bağlı kalır. Kapatmak için tepsideki simgeye sağ tıkla.',
    );
  }
  final overrides = await bootstrap();
  runApp(ProviderScope(overrides: overrides, child: const KopruApp()));
}
