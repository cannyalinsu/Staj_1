import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/services/reminder_service.dart';
import 'l10n/app_strings.dart';
import 'routing/router.dart';
import 'routing/routes.dart';
import 'ui/core/themes/app_theme.dart';
import 'ui/core/view_models/preferences.dart';

class SubtrackApp extends StatefulWidget {
  const SubtrackApp({super.key, this.openRequests, this.initialId});

  /// Bildirime dokunulunca açılacak aboneliklerin kimlikleri.
  final Stream<int>? openRequests;

  /// Uygulama bir bildirimle açıldıysa açılacak abonelik.
  final int? initialId;

  @override
  State<SubtrackApp> createState() => _SubtrackAppState();
}

class _SubtrackAppState extends State<SubtrackApp> {
  // Router bir kez oluşturulmalı; build içinde oluşturulursa
  // tema her değiştiğinde sayfa geçmişi sıfırlanır.
  late final GoRouter _router = createRouter();
  StreamSubscription<int>? _openRequests;

  @override
  void initState() {
    super.initState();
    _openRequests = widget.openRequests?.listen(_open);
    final initial = widget.initialId;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(initial));
    }
  }

  void _open(int id) => _router.push(
    id == ReminderService.valueCheckTap ? Routes.valueCheck : Routes.edit(id),
  );

  @override
  void dispose() {
    _openRequests?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<Preferences>();
    return MaterialApp.router(
      title: 'Subtrack',
      locale: prefs.locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: [
        AppStrings.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: prefs.themeMode,
      routerConfig: _router,
    );
  }
}
