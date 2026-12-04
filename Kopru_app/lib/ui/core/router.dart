import 'package:go_router/go_router.dart';

import '../features/host/views/host_screen.dart';
import '../features/remote/views/pair_screen.dart';
import '../features/remote/views/remote_home_screen.dart';

/// Bilgisayarda tek pencere, telefonda ana ekran + QR okuyucu.
GoRouter buildRouter({required bool host}) => GoRouter(
  routes: host
      ? [GoRoute(path: '/', builder: (_, _) => const HostScreen())]
      : [
          GoRoute(path: '/', builder: (_, _) => const RemoteHomeScreen()),
          GoRoute(path: '/pair', builder: (_, _) => const PairScreen()),
        ],
);
