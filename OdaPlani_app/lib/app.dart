import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/core/themes/app_theme.dart';
import 'ui/features/furniture/views/furniture_screen.dart';
import 'ui/features/measure/views/measure_screen.dart';
import 'ui/features/plan/views/plan_editor_screen.dart';
import 'ui/features/room/views/room_screen.dart';
import 'ui/features/rooms/views/rooms_screen.dart';

final router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const RoomsScreen(),
      routes: [
        GoRoute(
          path: 'room/:id',
          builder: (_, s) => RoomScreen(id: int.parse(s.pathParameters['id']!)),
          routes: [
            GoRoute(
              path: 'measure',
              builder: (_, s) =>
                  MeasureScreen(roomId: int.parse(s.pathParameters['id']!)),
            ),
            GoRoute(
              path: 'plan',
              builder: (_, s) =>
                  PlanEditorScreen(roomId: int.parse(s.pathParameters['id']!)),
            ),
            GoRoute(
              path: 'furniture',
              builder: (_, s) =>
                  FurnitureScreen(roomId: int.parse(s.pathParameters['id']!)),
            ),
          ],
        ),
      ],
    ),
  ],
);

class OdaPlaniApp extends StatelessWidget {
  const OdaPlaniApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Oda Planı',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: router,
    );
  }
}
