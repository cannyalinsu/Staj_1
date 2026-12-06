import 'package:material_ui/material_ui.dart';

import '../../../domain/models/document.dart';
import '../../../domain/money.dart';
import '../format.dart';
import '../themes/app_theme.dart';
import 'parts.dart';

/// Satırın altındaki renkli açıklama.
typedef Reason = (String text, Color color);

/// Belgeleri gün gün kartlara ayırır (yeniden eskiye sıralı gelmeli).
class DocGroups extends StatelessWidget {
  const DocGroups({
    super.key,
    required this.docs,
    required this.reason,
    required this.onTap,
    this.selected = const {},
    this.onLongPress,
  });

  final List<Doc> docs;
  final Reason Function(Doc) reason;
  final void Function(Doc) onTap;
  final Set<String> selected;
  final void Function(Doc)? onLongPress;

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<Doc>>{};
    for (final d in docs) {
      final t = d.date ?? d.createdAt;
      groups.putIfAbsent(DateTime(t.year, t.month, t.day), () => []).add(d);
    }
    return Column(
      children: [
        for (final g in groups.entries)
          Panel(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
            child: Column(
              children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: DividerLabel(dayHeader(g.key))),
                for (final d in g.value)
                  DocTile(
                    doc: d,
                    reason: reason(d),
                    selected: selected.contains(d.id),
                    onTap: () => onTap(d),
                    onLongPress: onLongPress == null ? null : () => onLongPress!(d),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class DocTile extends StatelessWidget {
  const DocTile({super.key, required this.doc, required this.reason, required this.onTap, this.selected = false, this.onLongPress});

  final Doc doc;
  final Reason reason;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Material(
      color: selected ? p.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              LetterBadge(doc.type.badge, selected: selected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.row.copyWith(color: p.ink)),
                    Text(reason.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.reason.copyWith(color: reason.$2)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(doc.total == null ? '—' : '${doc.isSale ? '+' : ''}${tl(doc.total!)}', style: AppText.amount.copyWith(color: doc.isSale ? p.ok : p.ink)),
            ],
          ),
        ),
      ),
    );
  }
}
