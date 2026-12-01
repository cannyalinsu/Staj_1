import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../view_models/sign_in_view_model.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.createViewModel});

  final SignInViewModel Function() createViewModel;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late final _vm = widget.createViewModel();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return Door(
      children: [
        const SizedBox(height: 40),
        const MagnetLetters('Roomies', size: 64),
        const SizedBox(height: 40),
        PinnedPaper(
          angle: -0.025,
          child: ListenableBuilder(
            listenable: _vm,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Süt bitti, çöp kimde,\nfaturayı kim ödedi?',
                  style: TextStyle(
                    fontFamily: AppTheme.hand,
                    fontSize: 30,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Evin ortak listesi herkesin telefonunda, aynı anda.',
                  style: TextStyle(fontSize: 16, color: p.inkSoft),
                ),
                const SizedBox(height: 24),
                MagnetButton(
                  label: 'Google ile giriş yap',
                  icon: Icons.login,
                  busy: _vm.busy,
                  onPressed: _vm.signIn,
                ),
                if (_vm.error != null) ...[
                  const SizedBox(height: 12),
                  Text(_vm.error!, style: TextStyle(color: p.error)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
