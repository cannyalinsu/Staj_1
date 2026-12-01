import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/home.dart';
import '../../../../domain/models/list_item.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../view_models/lists_view_model.dart';
import '../view_models/sync_view_model.dart';

/// Kapıya iliştirilmiş ortak liste.
class ListPaper extends StatefulWidget {
  const ListPaper({
    super.key,
    required this.viewModel,
    required this.list,
    required this.home,
    required this.userId,
    required this.sync,
  });

  final ListsViewModel viewModel;
  final ListKind list;
  final Home home;
  final String userId;
  final SyncViewModel sync;

  @override
  State<ListPaper> createState() => _ListPaperState();
}

class _ListPaperState extends State<ListPaper> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  bool get _shopping => widget.list == ListKind.shopping;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    if (widget.viewModel.add(widget.list, _text.text)) _text.clear();
    // Art arda eklemek için klavye açık kalır.
    _focus.requestFocus();
  }

  Member? _member(String id) {
    for (final m in widget.home.members) {
      if (m.id == id) return m;
    }
    return null;
  }

  String _who(String id, {required String me, required String other}) {
    if (id == widget.userId) return 'Sen $me';
    final name = _member(id)?.name.split(' ').first ?? 'Eski ev arkadaşı';
    return '$name $other';
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final vm = widget.viewModel;
    final open = vm.open(widget.list);
    final done = vm.done(widget.list);

    Widget row(ListItem item) {
      final by = item.doneBy ?? item.createdBy;
      final waiting = item.pending && !widget.sync.online;
      final what = !item.done
          ? _who(by, me: 'ekledin', other: 'ekledi')
          : _shopping
          ? _who(by, me: 'aldın', other: 'aldı')
          : _who(by, me: 'yaptın', other: 'yaptı');
      return _ItemRow(
        key: ValueKey(item.id),
        item: item,
        color: switch (_member(by)) {
          final m? => p.magnets[m.color],
          null => p.inkSoft,
        },
        caption: waiting ? '$what · gönderilecek' : what,
        fresh: vm.isFresh(item),
        onToggle: () => vm.toggle(item),
        onDelete: () => vm.delete(item),
      );
    }

    return PinnedPaper(
      magnet: _shopping ? 4 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _shopping ? 'Alışveriş' : 'Yapılacaklar',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          if (vm.loaded && open.isEmpty && done.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _shopping
                    ? 'Dolap tam takır mı? İlk eksiği yaz.'
                    : 'Yapılacak bir şey yok. Şimdilik.',
                style: TextStyle(fontSize: 16, color: p.inkSoft),
              ),
            ),
          for (final item in open) row(item),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  maxLength: ListsViewModel.maxText,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onEditingComplete: _add,
                  cursorColor: p.ink,
                  style: TextStyle(
                    fontFamily: AppTheme.hand,
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: _shopping ? 'Ne eksik?' : 'Ne yapılacak?',
                    hintStyle: TextStyle(color: p.inkSoft),
                    counterText: '',
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: p.inkSoft),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: p.ink, width: 2),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: _shopping ? 'Alışverişe ekle' : 'Yapılacaklara ekle',
                onPressed: _add,
                color: p.ink,
                icon: const Icon(Icons.add_circle, size: 30),
              ),
            ],
          ),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final item in done) row(item),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => vm.clearDone(widget.list),
                style: TextButton.styleFrom(
                  foregroundColor: p.ink,
                  minimumSize: const Size(0, 48),
                ),
                child: Text(
                  _shopping ? 'Alınanları temizle' : 'Bitenleri temizle',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.color,
    required this.caption,
    required this.fresh,
    required this.onToggle,
    required this.onDelete,
  });

  final ListItem item;
  final Color color;
  final String caption;
  final bool fresh;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final content = Row(
      children: [
        Expanded(
          child: Semantics(
            checked: item.done,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  children: [
                    Icon(
                      item.done
                          ? Icons.check_box
                          : Icons.check_box_outline_blank,
                      color: item.done ? color : p.ink,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.text,
                            style: TextStyle(
                              fontFamily: AppTheme.hand,
                              fontSize: 26,
                              height: 1.05,
                              fontWeight: FontWeight.w600,
                              color: item.done ? p.inkSoft : p.ink,
                              decoration: item.done
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Text(
                            caption,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: '${item.text}: sil',
          onPressed: onDelete,
          color: p.inkSoft,
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    );
    if (!fresh) return content;
    // Başkasının eklediği madde, ekleyenin rengiyle bir an parlar.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.35, end: 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 1600),
      builder: (context, alpha, child) => ColoredBox(
        color: color.withValues(alpha: alpha),
        child: child,
      ),
      child: content,
    );
  }
}
