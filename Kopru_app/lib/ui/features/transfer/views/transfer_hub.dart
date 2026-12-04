import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/surfaces.dart';
import '../../clipboard/views/clipboard_page.dart';
import '../view_models/transfer_view_model.dart';
import 'files_page.dart';

/// Aktar sekmesi: pano ve dosyalar aynı yerde, üstteki seçiciyle.
class TransferHub extends ConsumerWidget {
  const TransferHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(hubSectionProvider);
    final busy = ref.watch(
      transferViewModelProvider.select((s) => s.transfers.any((t) => t.active)),
    );
    final header = SegmentSwitch(
      labels: const ['Pano', 'Dosyalar'],
      index: section,
      dots: {if (busy && section != 1) 1},
      onSelect: ref.read(hubSectionProvider.notifier).select,
    );
    return section == 0
        ? ClipboardPage(header: header)
        : FilesPage(header: header);
  }
}
