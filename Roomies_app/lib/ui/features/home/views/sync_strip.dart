import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../view_models/sync_view_model.dart';

/// Çevrimdışı / gönderiliyor / eşitlendi şeridi.
class SyncStrip extends StatelessWidget {
  const SyncStrip({super.key, required this.viewModel});

  final SyncViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final n = viewModel.pending;
        final (IconData, String)? content = switch (viewModel.state) {
          SyncState.idle => null,
          SyncState.offline => (
            Icons.cloud_off,
            n > 0
                ? 'Çevrimdışısın · $n değişiklik bekliyor'
                : 'Çevrimdışısın. Yazdıkların bağlanınca gönderilir.',
          ),
          SyncState.sending => (
            Icons.cloud_upload,
            '$n değişiklik gönderiliyor',
          ),
          SyncState.synced => (Icons.cloud_done, 'Hepsi gönderildi'),
        };
        return AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: content == null
              ? const SizedBox(width: double.infinity)
              : Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: p.paper,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Row(
                      children: [
                        Icon(content.$1, color: p.ink, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            content.$2,
                            style: TextStyle(
                              color: p.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
