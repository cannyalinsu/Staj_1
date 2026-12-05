import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/pill_button.dart';

/// Konum izninden önce gösterilir: iznin ne için istendiğini ve
/// verilmezse ne olacağını anlatır. Devam → true, geç → false.
class NamePermissionSheet extends StatelessWidget {
  const NamePermissionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Preview(palette: p),
            const SizedBox(height: 24),
            const Text('Ağ adını da gösterelim mi?', style: AppText.title),
            const SizedBox(height: 16),
            _Point(
              icon: Icons.wifi_rounded,
              text: 'Android, bağlı ağın adını okumak için konum izni istiyor. '
                  'Sinyali ölçmek için bu izin gerekmez.',
            ),
            _Point(
              icon: Icons.location_off_outlined,
              text: 'Konumun kaydedilmez ve hiçbir yere gönderilmez. '
                  'Uygulama internete veri yollamaz.',
            ),
            _Point(
              icon: Icons.check_circle_outline_rounded,
              text: 'İzin vermesen de ölçüm aynen çalışır, yalnız ağ adı görünmez.',
            ),
            const SizedBox(height: 20),
            PillButton(label: 'Devam', onPressed: () => Navigator.pop(context, true)),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('İzin vermeden geç', style: AppText.label.copyWith(color: p.ink)),
            ),
          ],
        ),
      ),
    );
  }
}

/// İzin verilince ölçüm kartında ne görüneceğinin küçük örneği.
class _Preview extends StatelessWidget {
  const _Preview({required this.palette});
  final CekimPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        decoration: BoxDecoration(
          color: p.field,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: p.bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.line, width: 2),
          ),
          child: Row(
            children: [
              Icon(Icons.circle, size: 12, color: p.excellent),
              const SizedBox(width: 10),
              Text('-52 dBm', style: AppText.label.copyWith(fontSize: 18, fontWeight: FontWeight.w800)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Color.lerp(p.bg, p.accent, 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.accent, width: 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Ev_İnterneti', style: AppText.label.copyWith(color: p.accent)),
                    const SizedBox(width: 6),
                    Text('5 GHZ', style: AppText.small.copyWith(fontSize: 11, color: p.inkSoft)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: p.inkSoft),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppText.body.copyWith(fontSize: 15))),
        ],
      ),
    );
  }
}
