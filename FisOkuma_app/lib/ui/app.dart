import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/repositories/ledger.dart';
import 'core/themes/app_theme.dart';
import 'features/advisor/views/advisor_home_screen.dart';
import 'features/client/views/client_home_screen.dart';
import 'features/start/views/client_setup_screen.dart';
import 'features/start/views/company_form_screen.dart';
import 'features/start/views/update_screen.dart';
import 'features/start/views/welcome_screen.dart';

class MizanApp extends StatelessWidget {
  const MizanApp({super.key, this.update});

  /// true olursa uygulama yerine güncelleme ekranı (bkz. update_check.dart).
  final ValueListenable<bool>? update;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mizan',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('tr'),
    supportedLocales: const [Locale('tr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const _Root(),
    builder: (context, child) => update == null
        ? child!
        : ValueListenableBuilder<bool>(valueListenable: update!, builder: (_, must, _) => must ? const UpdateScreen() : child!),
  );
}

/// Kipe ve role göre açılış ekranı.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final (cloud, syncing, role, company) = context.select<Ledger, (bool, bool, Role?, String?)>(
      (l) => (l.cloud, l.syncing, l.role, l.myCompany?.id),
    );
    if (syncing) return const _Syncing();
    return switch (role) {
      null when cloud => const RoleScreen(),
      null => const WelcomeScreen(),
      Role.client when company == null => cloud ? const ClientSetupScreen() : const CompanyFormScreen(mine: true),
      Role.client => ClientHomeScreen(key: ValueKey(company), companyId: company!),
      Role.advisor => const AdvisorHomeScreen(),
    };
  }
}

class _Syncing extends StatelessWidget {
  const _Syncing();

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(dimension: 30, child: CircularProgressIndicator(strokeWidth: 3, color: p.accent)),
            const SizedBox(height: 16),
            Text('Belgeler eşitleniyor', style: AppText.body.copyWith(color: p.ink2)),
          ],
        ),
      ),
    );
  }
}
