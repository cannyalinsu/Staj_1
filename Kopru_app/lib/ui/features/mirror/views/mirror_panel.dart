import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/mirror_view_model.dart';

/// Durum ekranında bildirim yansıtma: izin, aç/kapat, iletilen sayısı ve
/// uygulama susturma.
class MirrorPanel extends ConsumerWidget {
  const MirrorPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final s = ref.watch(mirrorViewModelProvider);
    final vm = ref.read(mirrorViewModelProvider.notifier);

    return Panel(
      tint: s.active ? p.electric : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel('Bildirimler'),
              const Spacer(),
              if (s.access) _Switch(on: s.enabled, onTap: vm.toggle),
            ],
          ),
          const SizedBox(height: 16),
          if (!s.access) ...[
            Text(
              'Telefon bildirimleri ve çalan müzik bilgisayarda da görünsün. '
              'Ayarlar\'da Köprü\'ye bildirim erişimi ver.',
              style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 18),
            PillButton(
              label: 'İzin ver',
              solid: true,
              onPressed: vm.openSettings,
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${s.sent}', style: AppTheme.number(p, 44)),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SectionLabel('İletildi', size: 12, color: p.muted),
                ),
                const Spacer(),
                if (s.apps.isNotEmpty)
                  TextButton(
                    onPressed: () => _showApps(context),
                    child: Text(
                      s.muted.isEmpty
                          ? 'UYGULAMALAR'
                          : 'UYGULAMALAR · ${s.muted.length} SESSİZ',
                      style: AppTheme.label(p, size: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              s.enabled
                  ? 'Yeni bildirimler bilgisayarda gösterilir; orada '
                        'kapatınca telefondan da silinir.'
                  : 'Kapalı: bildirimler bilgisayara gitmiyor.',
              style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 16),
            Divider(color: p.stroke, height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.private
                        ? 'İçerik gizli: bilgisayarda yalnız uygulama adı '
                              'görünür.'
                        : 'Mesaj içeriği bilgisayarda görünür.',
                    style: TextStyle(color: p.muted, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 12),
                _Switch(
                  on: s.private,
                  labels: const ('Gizli', 'Görünür'),
                  onTap: vm.togglePrivate,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _showApps(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _AppsSheet(),
  );
}

class _Switch extends StatelessWidget {
  const _Switch({
    required this.on,
    required this.onTap,
    this.labels = const ('Açık', 'Kapalı'),
  });
  final bool on;
  final VoidCallback onTap;
  final (String, String) labels;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: on ? p.text : p.panelHigh,
      shape: StadiumBorder(side: BorderSide(color: on ? p.text : p.stroke)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SectionLabel(
            on ? labels.$1 : labels.$2,
            size: 12,
            color: on ? p.bgBottom : p.muted,
          ),
        ),
      ),
    );
  }
}

/// Bildirimi görülen uygulamalar; dokununca susturulur ya da açılır.
class _AppsSheet extends ConsumerWidget {
  const _AppsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final s = ref.watch(mirrorViewModelProvider);
    final vm = ref.read(mirrorViewModelProvider.notifier);
    final apps = s.apps.values.toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        children: [
          const SectionLabel('Uygulamalar'),
          const SizedBox(height: 6),
          Text(
            'Susturulan uygulamanın bildirimleri bilgisayara gitmez.',
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
          const SizedBox(height: 14),
          for (final a in apps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${a.count} bildirim',
                          style: TextStyle(color: p.faint, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  _Switch(
                    on: !s.muted.contains(a.package),
                    onTap: () => vm.toggleMute(a.package),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
