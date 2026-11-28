import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../ui/core/view_models/preferences.dart';
import '../ui/features/edit/view_models/edit_view_model.dart';
import '../ui/features/edit/views/edit_screen.dart';
import '../ui/features/home/view_models/home_view_model.dart';
import '../ui/features/home/views/home_screen.dart';
import '../ui/features/settings/views/settings_screen.dart';
import 'routes.dart';

/// Hangi adreste hangi ekranın açılacağını tanımlar.
/// ViewModel'ler burada oluşturulup repository'ler içine verilir.
GoRouter createRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    GoRoute(
      path: Routes.home,
      builder: (context, state) => HomeScreen(
        createViewModel: () => HomeViewModel(
          repository: context.read(),
          preferences: context.read(),
        ),
      ),
    ),
    GoRoute(
      path: Routes.newSubscription,
      builder: (context, state) => EditScreen(
        createViewModel: () => EditViewModel(
          repository: context.read(),
          defaultCurrency: context.read<Preferences>().mainCurrency,
          locale: AppStrings.of(context).localeName,
        ),
      ),
    ),
    GoRoute(
      path: Routes.editPath,
      builder: (context, state) => EditScreen(
        createViewModel: () => EditViewModel(
          repository: context.read(),
          defaultCurrency: context.read<Preferences>().mainCurrency,
          locale: AppStrings.of(context).localeName,
          subscriptionId: int.tryParse(state.pathParameters['id'] ?? ''),
        ),
      ),
    ),
    GoRoute(
      path: Routes.settings,
      builder: (context, state) => const SettingsScreen(),
    ),
  ],
);
