import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'routing/router.dart';
import 'ui/core/themes/app_theme.dart';
import 'ui/core/view_models/theme_view_model.dart';

class NotesApp extends StatefulWidget {
  const NotesApp({super.key});

  @override
  State<NotesApp> createState() => _NotesAppState();
}

class _NotesAppState extends State<NotesApp> {
  // Router bir kez oluşturulmalı; build içinde oluşturulursa
  // tema her değiştiğinde sayfa geçmişi sıfırlanır.
  late final GoRouter _router = createRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Notlarım',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: context.watch<ThemeViewModel>().themeMode,
      routerConfig: _router,
    );
  }
}
