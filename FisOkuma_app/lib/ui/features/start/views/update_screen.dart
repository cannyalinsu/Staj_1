import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/themes/app_theme.dart';

/// Sunucu bu sürümü artık kabul etmiyorsa (bkz. update_check.dart) uygulamanın yerine gösterilir.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key});

  static const _store = 'market://details?id=com.murekkep.mizan';
  static const _web = 'https://play.google.com/store/apps/details?id=com.murekkep.mizan';

  Future<void> _open() async {
    if (!await launchUrl(Uri.parse(_store), mode: LaunchMode.externalApplication)) {
      await launchUrl(Uri.parse(_web), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Güncelleme gerekli', style: AppText.title.copyWith(color: p.ink)),
              const SizedBox(height: 12),
              Text(
                'Bu sürümde bir sorun düzeltildi. Kayıtlarının doğru tutulması için devam etmeden önce Mizan\'ı güncelle.',
                style: AppText.body.copyWith(color: p.ink2),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _open,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
                child: Text('Play Store\'da güncelle', style: AppText.button.copyWith(fontSize: 16)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
