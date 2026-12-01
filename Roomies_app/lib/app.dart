import 'package:material_ui/material_ui.dart';

import 'data/repositories/auth_repository.dart';
import 'data/repositories/chores_repository.dart';
import 'data/repositories/expenses_repository.dart';
import 'data/repositories/home_repository.dart';
import 'data/repositories/items_repository.dart';
import 'data/services/connectivity_service.dart';
import 'data/services/notification_service.dart';
import 'ui/core/themes/app_theme.dart';
import 'ui/core/widgets/door.dart';
import 'ui/features/home/view_models/chores_view_model.dart';
import 'ui/features/home/view_models/expenses_view_model.dart';
import 'ui/features/home/view_models/home_alerts.dart';
import 'ui/features/home/view_models/lists_view_model.dart';
import 'ui/features/home/view_models/sync_view_model.dart';
import 'ui/features/home/views/home_screen.dart';
import 'ui/features/home_setup/view_models/home_setup_view_model.dart';
import 'ui/features/home_setup/views/home_setup_screen.dart';
import 'ui/features/session/view_models/session_view_model.dart';
import 'ui/features/sign_in/view_models/sign_in_view_model.dart';
import 'ui/features/sign_in/views/sign_in_screen.dart';

class RoomiesApp extends StatefulWidget {
  const RoomiesApp({
    super.key,
    required this.auth,
    required this.homes,
    required this.items,
    required this.chores,
    required this.expenses,
    required this.notifications,
    required this.connectivity,
  });

  final AuthRepository auth;
  final HomeRepository homes;
  final ItemsRepository items;
  final ChoresRepository chores;
  final ExpensesRepository expenses;
  final NotificationService notifications;
  final ConnectivityService connectivity;

  @override
  State<RoomiesApp> createState() => _RoomiesAppState();
}

class _RoomiesAppState extends State<RoomiesApp> {
  late final _session = SessionViewModel(
    auth: widget.auth,
    homes: widget.homes,
  );

  @override
  void initState() {
    super.initState();
    _session.addListener(_clearAlerts);
  }

  /// Evden veya hesaptan çıkınca eski evin hatırlatmaları çalmasın.
  void _clearAlerts() {
    if (_session.stage case SessionStage.signedOut || SessionStage.noHome) {
      widget.notifications.cancelAll().catchError(
        (Object e) => debugPrint('Bildirim hatası: $e'),
      );
    }
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Roomies',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    home: ListenableBuilder(
      listenable: _session,
      builder: (context, _) => switch (_session.stage) {
        SessionStage.loading => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        SessionStage.signedOut => SignInScreen(
          createViewModel: () => SignInViewModel(auth: widget.auth),
        ),
        SessionStage.noHome => HomeSetupScreen(
          createViewModel: () =>
              HomeSetupViewModel(homes: widget.homes, user: _session.user!),
          onSignOut: _session.signOut,
        ),
        SessionStage.home => HomeScreen(
          key: ValueKey(_session.home!.id),
          session: _session,
          home: _session.home!,
          createLists: () => ListsViewModel(
            items: widget.items,
            homeId: _session.home!.id,
            userId: _session.user!.id,
          ),
          createExpenses: () => ExpensesViewModel(
            expenses: widget.expenses,
            homeId: _session.home!.id,
            userId: _session.user!.id,
          ),
          createSync: (sources) => SyncViewModel(
            connectivity: widget.connectivity,
            sources: sources,
          ),
          createAlerts: () => HomeAlerts(service: widget.notifications),
          createChores: () => ChoresViewModel(
            chores: widget.chores,
            homeId: _session.home!.id,
            userId: _session.user!.id,
          ),
        ),
        SessionStage.error => Door(
          children: [
            const SizedBox(height: 80),
            PinnedPaper(
              child: Column(
                children: [
                  const Text(
                    'Evine ulaşılamadı. İnternetini kontrol et.',
                    style: TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  MagnetButton(label: 'Tekrar dene', onPressed: _session.retry),
                ],
              ),
            ),
          ],
        ),
      },
    ),
  );
}
