import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import 'advisor_home_screen.dart';

/// Bu genişlikten itibaren müşavir ekranı iki bölmeli masa olur (web, tablet).
const deskWidth = 1000.0;

/// Müşavir masası: solda mükellefler, sağda seçilen firmanın kuyruğu. Sağ bölme kendi gezinme
/// yığınına sahiptir; belge, aktarım ve defter ekranları orada açılır, sol liste yerinde kalır.
class AdvisorDesk extends StatefulWidget {
  const AdvisorDesk({super.key});

  @override
  State<AdvisorDesk> createState() => _AdvisorDeskState();
}

class _AdvisorDeskState extends State<AdvisorDesk> {
  String? _company;
  Widget? _page;
  var _gen = 0;
  late final _observer = _Back(() {
    if (mounted) setState(() => _company = _page = null);
  });

  void _open(Widget page, {String? companyId}) => setState(() {
    _company = companyId;
    _page = page;
    _gen++;
  });

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 400,
            child: AdvisorHomeScreen(selected: _company, onOpen: _open),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.line),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Navigator(
                  key: ValueKey(_gen),
                  observers: [_observer],
                  // Altta hep boş sayfa durur: açılan sayfa geri okuyla kapanınca masa boş hâline döner.
                  // Sayfa burada yakalanır; kapanış animasyonu sürerken _page boşalmış olabilir.
                  onGenerateInitialRoutes: (_, _) => [
                    MaterialPageRoute<void>(builder: (_) => const _Pick()),
                    if (_page case final page?) MaterialPageRoute<void>(builder: (_) => page),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Back extends NavigatorObserver {
  _Back(this.onRoot);
  final VoidCallback onRoot;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute?.isFirst ?? false) WidgetsBinding.instance.addPostFrameCallback((_) => onRoot());
  }
}

class _Pick extends StatelessWidget {
  const _Pick();

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Mükellef seç', style: AppText.title.copyWith(color: p.ink)),
            const SizedBox(height: 6),
            Text('Kuyruğu burada açılır; belgeleri sırayla onaylarsın.', style: AppText.body.copyWith(color: p.muted)),
          ],
        ),
      ),
    );
  }
}
