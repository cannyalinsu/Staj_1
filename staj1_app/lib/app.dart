import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'routing/router.dart';
import 'routing/routes.dart';
import 'ui/core/themes/app_theme.dart';
import 'ui/core/view_models/theme_view_model.dart';

class NotesApp extends StatefulWidget {
  const NotesApp({super.key, this.noteOpenRequests, this.initialNoteId});

  /// Bildirime dokunulunca açılacak notların kimlikleri.
  final Stream<int>? noteOpenRequests;

  /// Uygulama bir bildirimle açıldıysa açılacak not.
  final int? initialNoteId;

  @override
  State<NotesApp> createState() => _NotesAppState();
}

class _NotesAppState extends State<NotesApp> {
  // Router bir kez oluşturulmalı; build içinde oluşturulursa
  // tema her değiştiğinde sayfa geçmişi sıfırlanır.
  late final GoRouter _router = createRouter();
  StreamSubscription<int>? _openRequests;

  @override
  void initState() {
    super.initState();
    _openRequests = widget.noteOpenRequests?.listen(_openNote);
    final initial = widget.initialNoteId;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openNote(initial));
    }
  }

  void _openNote(int id) => _router.push(Routes.note(id));

  @override
  void dispose() {
    _openRequests?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Notlarım',
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: context.watch<ThemeViewModel>().themeMode,
      routerConfig: _router,
    );
  }
}
