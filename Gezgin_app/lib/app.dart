import 'package:material_ui/material_ui.dart';

import 'ui/core/themes/app_theme.dart';
import 'ui/features/map/views/map_screen.dart';

class GezginApp extends StatelessWidget {
  const GezginApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gezgin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const MapScreen(),
    );
  }
}
