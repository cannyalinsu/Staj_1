import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/ar_service.dart';
import '../../../core/themes/app_theme.dart';
import '../view_models/rooms_view_model.dart';

/// AR hazır değilse listenin üstünde durum ve kurulum düğmesi gösterir.
class ArStatusCard extends ConsumerWidget {
  const ArStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(arStatusProvider).value;
    if (status == null || status == ArStatus.ready) return const SizedBox();
    final p = OdaPalette.of(context);
    final (text, canInstall) = switch (status) {
      ArStatus.needsInstall => (
          'AR ölçüm için "Google Play Hizmetleri (AR)" gerekli.',
          true,
        ),
      ArStatus.installing => ("Kurulum Play Store'da sürüyor…", false),
      ArStatus.checking => ('AR desteği kontrol ediliyor…', false),
      _ => (
          'Bu cihaz AR desteklemiyor. Odaları elle çizerek ekleyebilirsin.',
          false,
        ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(
          color: p.tape.withValues(alpha: 0.18),
          border: Border(left: BorderSide(color: p.tape, width: 4)),
        ),
        child: Row(
          children: [
            Icon(Icons.view_in_ar_outlined, color: p.ink, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
            if (canInstall)
              TextButton(
                onPressed: () => ref.read(arStatusProvider.notifier).install(),
                child: const Text('Kur'),
              ),
          ],
        ),
      ),
    );
  }
}
