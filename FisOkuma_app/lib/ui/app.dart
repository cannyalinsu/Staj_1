import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/repositories/ledger.dart';
import 'core/themes/app_theme.dart';
import 'features/advisor/views/advisor_home_screen.dart';
import 'features/client/views/client_home_screen.dart';
import 'features/start/views/company_form_screen.dart';
import 'features/start/views/welcome_screen.dart';

class MizanApp extends StatelessWidget {
  const MizanApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mizan',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('tr'),
    supportedLocales: const [Locale('tr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const _Root(),
  );
}

/// Role göre açılış ekranı.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final (role, company) = context.select<Ledger, (Role?, int?)>((l) => (l.role, l.myCompany?.id));
    return switch (role) {
      null => const WelcomeScreen(),
      Role.client when company == null => const CompanyFormScreen(mine: true),
      Role.client => ClientHomeScreen(key: ValueKey(company), companyId: company!),
      Role.advisor => const AdvisorHomeScreen(),
    };
  }
}
