import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../../remote/view_models/remote_view_model.dart';
import 'screen_page.dart';

/// Kumanda > Ekran: bilgisayar ekranını tam ekran açar.
class ScreenEntryPage extends ConsumerWidget {
  const ScreenEntryPage({super.key, required this.header});

  final Widget header;

  static const _hints = [
    ('Dokun', 'Tıkla'),
    ('Çift dokun', 'Çift tıkla, aç'),
    ('Uzun bas', 'Sağ tık'),
    ('Tek parmakla sürükle', 'Sürükle-bırak'),
    ('İki parmakla kaydır', 'Sayfayı kaydır'),
    ('İki parmakla aç', 'Yakınlaştır'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final remote = ref.watch(remoteViewModelProvider.select((s) => s.viaRelay));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerLeft, child: header),
          const SizedBox(height: 24),
          Panel(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionLabel('Bilgisayar ekranı', size: 13),
                const SizedBox(height: 6),
                Text(
                  'Ekran telefonda görünür; dokunduğun yer bilgisayarda '
                  'tıklanır. Bilgisayarda bir kez izin vermen gerekir.',
                  style: TextStyle(color: p.muted, fontSize: 14, height: 1.4),
                ),
                const SizedBox(height: 14),
                for (final (gesture, action) in _hints)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            gesture,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(action, style: TextStyle(color: p.muted)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Spacer(),
          if (remote)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                'İnternetten bağlıyken ekran açılmaz: aynı Wi-Fi ağı gerekir.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.danger, fontSize: 14),
              ),
            ),
          PillButton(
            label: 'Ekranı aç',
            solid: true,
            onPressed: remote ? null : () => openScreenPage(context),
          ),
        ],
      ),
    );
  }
}
