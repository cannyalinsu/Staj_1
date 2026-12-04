import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/core/providers.dart';
import 'ui/core/router.dart';
import 'ui/core/themes/app_theme.dart';

class KopruApp extends ConsumerStatefulWidget {
  const KopruApp({super.key});

  @override
  ConsumerState<KopruApp> createState() => _KopruAppState();
}

class _KopruAppState extends ConsumerState<KopruApp> {
  late final _router = buildRouter(host: ref.read(isHostProvider));

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Köprü',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(),
    routerConfig: _router,
  );
}
