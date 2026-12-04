import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/surfaces.dart';
import 'media_page.dart';
import 'presentation_page.dart';

/// Kumanda sekmesinde açık bölüm: 0 sunum, 1 medya.
class ControlSection extends Notifier<int> {
  @override
  int build() => 0;
  void select(int i) => state = i;
}

final controlSectionProvider = NotifierProvider<ControlSection, int>(
  ControlSection.new,
);

/// Kumanda sekmesi: sunum ve medya kumandası, üstteki seçiciyle.
class ControlHub extends ConsumerWidget {
  const ControlHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(controlSectionProvider);
    final header = SegmentSwitch(
      labels: const ['Sunum', 'Medya'],
      index: section,
      onSelect: ref.read(controlSectionProvider.notifier).select,
    );
    return section == 0
        ? PresentationPage(header: header)
        : MediaPage(header: header);
  }
}
