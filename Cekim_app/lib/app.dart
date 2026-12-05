import 'package:material_ui/material_ui.dart';

import 'ui/core/themes/app_theme.dart';
import 'ui/features/home/views/home_screen.dart';

class CekimApp extends StatelessWidget {
  const CekimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Çekim',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const HomeScreen(),
    );
  }
}
