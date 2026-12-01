import 'package:material_ui/material_ui.dart';

import '../../../../domain/invite_code.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../view_models/home_setup_view_model.dart';
import 'scan_screen.dart';

/// Evi olmayan kullanıcı: yeni ev kurar veya kodla katılır.
class HomeSetupScreen extends StatefulWidget {
  const HomeSetupScreen({
    super.key,
    required this.createViewModel,
    required this.onSignOut,
  });

  final HomeSetupViewModel Function() createViewModel;
  final VoidCallback onSignOut;

  @override
  State<HomeSetupScreen> createState() => _HomeSetupScreenState();
}

class _HomeSetupScreenState extends State<HomeSetupScreen> {
  late final _vm = widget.createViewModel();
  final _name = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _vm.dispose();
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const ScanScreen()));
    if (code == null || !mounted) return;
    _code.text = code;
    await _vm.join(code);
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    Widget title(String text) => Text(
      text,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
    );
    Widget error(String? text) => text == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(text, style: TextStyle(color: p.error)),
          );

    return Door(
      trailing: TextButton(
        onPressed: widget.onSignOut,
        style: TextButton.styleFrom(foregroundColor: p.onDoor),
        child: const Text('Çıkış yap'),
      ),
      children: [
        const MagnetLetters('Hangi ev?', size: 44),
        const SizedBox(height: 24),
        ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => Column(
            children: [
              PinnedPaper(
                magnet: 1,
                angle: 0.012,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title('Davetin var mı?'),
                    const SizedBox(height: 8),
                    PaperField(
                      controller: _code,
                      label: 'Davet kodu',
                      maxLength: InviteCode.length + 2,
                      capitalization: TextCapitalization.characters,
                      onSubmitted: () => _vm.join(_code.text),
                    ),
                    const SizedBox(height: 16),
                    MagnetButton(
                      label: 'Eve katıl',
                      color: 1,
                      busy: _vm.busy == SetupAction.join,
                      onPressed: _vm.busy != null
                          ? null
                          : () => _vm.join(_code.text),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: TextButton.icon(
                        onPressed: _vm.busy != null ? null : _scan,
                        style: TextButton.styleFrom(
                          foregroundColor: p.ink,
                          minimumSize: const Size(0, 48),
                        ),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('QR kod okut'),
                      ),
                    ),
                    error(_vm.joinError),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              PinnedPaper(
                angle: -0.012,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title('Yeni ev kur'),
                    const SizedBox(height: 8),
                    PaperField(
                      controller: _name,
                      label: 'Evin adı',
                      maxLength: HomeSetupViewModel.maxName,
                      onSubmitted: () => _vm.create(_name.text),
                    ),
                    const SizedBox(height: 16),
                    MagnetButton(
                      label: 'Evi kur',
                      busy: _vm.busy == SetupAction.create,
                      onPressed: _vm.busy != null
                          ? null
                          : () => _vm.create(_name.text),
                    ),
                    error(_vm.createError),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
