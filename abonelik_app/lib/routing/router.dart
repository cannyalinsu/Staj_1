import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../ui/core/view_models/preferences.dart';
import '../ui/features/cancel/view_models/cancel_assistant_view_model.dart';
import '../ui/features/cancel/views/cancel_assistant_screen.dart';
import '../ui/features/edit/view_models/edit_view_model.dart';
import '../ui/features/edit/views/edit_screen.dart';
import '../ui/features/home/view_models/home_view_model.dart';
import '../ui/features/home/views/home_screen.dart';
import '../ui/features/pro/views/pro_screen.dart';
import '../ui/features/prices/view_models/price_radar_view_model.dart';
import '../ui/features/prices/views/price_radar_screen.dart';
import '../ui/features/savings/view_models/savings_view_model.dart';
import '../ui/features/savings/views/savings_screen.dart';
import '../ui/features/settings/views/settings_screen.dart';
import '../ui/features/shell/app_shell.dart';
import '../ui/features/subscriptions/view_models/subscriptions_view_model.dart';
import '../ui/features/subscriptions/views/subscriptions_screen.dart';
import '../ui/features/value_check/view_models/value_check_view_model.dart';
import '../ui/features/value_check/views/value_check_screen.dart';
import 'routes.dart';

/// Hangi adreste hangi ekranın açılacağını tanımlar.
/// ViewModel'ler burada oluşturulup repository'ler içine verilir.
/// Üç sekme alt menülü iskeletin içinde; düzenleme ve ayarlar onun üstünde
/// tam ekran açılır.
GoRouter createRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.home,
              builder: (context, state) => HomeScreen(
                createViewModel: () => HomeViewModel(
                  repository: context.read(),
                  usage: context.read(),
                  preferences: context.read(),
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.subscriptions,
              builder: (context, state) => SubscriptionsScreen(
                createViewModel: () => SubscriptionsViewModel(
                  repository: context.read(),
                  usage: context.read(),
                  preferences: context.read(),
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.savings,
              builder: (context, state) => SavingsScreen(
                createViewModel: () => SavingsViewModel(
                  repository: context.read(),
                  preferences: context.read(),
                ),
              ),
            ),
          ],
        ),
      ],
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
      path: Routes.cancelPath,
      builder: (context, state) => CancelAssistantScreen(
        createViewModel: () => CancelAssistantViewModel(
          repository: context.read(),
          links: context.read(),
          letters: context.read(),
          subscriptionId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
        ),
      ),
    ),
    GoRoute(
      path: Routes.valueCheck,
      builder: (context, state) => ValueCheckScreen(
        createViewModel: () => ValueCheckViewModel(
          subscriptions: context.read(),
          usage: context.read(),
        ),
      ),
    ),
    GoRoute(
      path: Routes.prices,
      builder: (context, state) => PriceRadarScreen(
        createViewModel: () => PriceRadarViewModel(repository: context.read()),
      ),
    ),
    GoRoute(
      path: Routes.pro,
      builder: (context, state) => ProScreen(
        limitReached: state.uri.queryParameters['reason'] == 'limit',
      ),
    ),
    GoRoute(
      path: Routes.settings,
      builder: (context, state) => const SettingsScreen(),
    ),
  ],
);
