import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/checklist_item.dart';
import '../../../core/themes/motion.dart';

/// Not içindeki yapılacaklar listesi: işaretleme, yazma, silme ve
/// sürükleyerek sıralama.
class ChecklistSection extends StatefulWidget {
  const ChecklistSection({
    super.key,
    required this.items,
    required this.onChanged,
    required this.onToggle,
    required this.onRemove,
    required this.onReorder,
    required this.onAddAfter,
    this.focusItemId,
  });

  final List<ChecklistItem> items;
  final void Function(String id, String text) onChanged;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onRemove;
  final void Function(int oldIndex, int newIndex) onReorder;

  /// "Enter"a basılınca altına yeni madde ekler; yeni maddenin id'sini döndürür.
  final String Function(String? afterId) onAddAfter;

  /// Bu id'li madde ilk çizildiğinde klavye ona odaklanır (yeni madde).
  final String? focusItemId;

  @override
  State<ChecklistSection> createState() => _ChecklistSectionState();
}

class _ChecklistSectionState extends State<ChecklistSection> {
  // Her madde için kalıcı bir metin denetleyicisi ve odak. Madde id'sine
  // göre tutulur ki sıralama değişince yazılar karışmasın.
  final _controllers = <String, TextEditingController>{};
  final _focusNodes = <String, FocusNode>{};
  String? _pendingFocus;

  /// İşaretlenip henüz yerine taşınmamış maddeler. Tik anında görünür,
  /// madde kısa bir süre sonra listenin sonuna iner (ışınlanmasın diye).
  final _pendingToggle = <String>{};

  void _toggle(String id) {
    if (!_pendingToggle.add(id)) return;
    setState(() {});
    Future.delayed(Motion.of(context, Motion.checkHold), () {
      // Ekran bu arada kapandıysa işaret dispose içinde zaten uygulandı.
      if (!mounted || !_pendingToggle.remove(id)) return;
      widget.onToggle(id);
    });
  }

  @override
  void initState() {
    super.initState();
    _pendingFocus = widget.focusItemId;
  }

  @override
  void didUpdateWidget(ChecklistSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusItemId != oldWidget.focusItemId) {
      _pendingFocus = widget.focusItemId;
    }
    // Silinen maddelerin kaynaklarını bırak.
    final ids = widget.items.map((i) => i.id).toSet();
    for (final id in _controllers.keys.toList()) {
      if (!ids.contains(id)) {
        _controllers.remove(id)!.dispose();
        _focusNodes.remove(id)!.dispose();
      }
    }
  }

  @override
  void dispose() {
    // Ekran, bekleme süresi dolmadan kapanırsa işaret kaybolmasın:
    // bekleyenleri hemen uygula (not, ViewModel kapanmadan önce kaydedilir).
    for (final id in _pendingToggle) {
      widget.onToggle(id);
    }
    _pendingToggle.clear();
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(ChecklistItem item) => _controllers
      .putIfAbsent(item.id, () => TextEditingController(text: item.text));

  FocusNode _focusFor(ChecklistItem item) =>
      _focusNodes.putIfAbsent(item.id, FocusNode.new);

  void _addAfter(String id) {
    final newId = widget.onAddAfter(id);
    setState(() => _pendingFocus = newId);
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pendingFocus;
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusNodes[pending]?.requestFocus();
        _pendingFocus = null;
      });
    }

    final done = widget.items.where((i) => i.done).length;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            'Yapılacaklar  $done/${widget.items.length}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: widget.items.length,
          onReorderItem: widget.onReorder,
          itemBuilder: (context, index) {
            final item = widget.items[index];
            return _ChecklistRow(
              key: ValueKey(item.id),
              index: index,
              item: item,
              controller: _controllerFor(item),
              focusNode: _focusFor(item),
              onChanged: (text) => widget.onChanged(item.id, text),
              done: item.done != _pendingToggle.contains(item.id),
              onToggle: () => _toggle(item.id),
              onRemove: () => widget.onRemove(item.id),
              onSubmitted: () => _addAfter(item.id),
            );
          },
        ),
        TextButton.icon(
          onPressed: () =>
              setState(() => _pendingFocus = widget.onAddAfter(null)),
          icon: const Icon(Icons.add),
          label: const Text('Madde ekle'),
        ),
      ],
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    super.key,
    required this.index,
    required this.item,
    required this.done,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onToggle,
    required this.onRemove,
    required this.onSubmitted,
  });

  final int index;
  final ChecklistItem item;

  /// Ekranda gösterilen işaret (taşınmayı bekleyen madde için önceden değişir).
  final bool done;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onToggle;
  final VoidCallback onRemove;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Icon(
                Icons.drag_indicator,
                size: 20,
                semanticLabel: 'Sürükle',
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Checkbox(value: done, onChanged: (_) => onToggle()),
          Expanded(
            // Tamamlanan madde soluklaşarak geri plana çekilir.
            child: AnimatedOpacity(
              opacity: done ? 0.55 : 1,
              duration: Motion.of(context, const Duration(milliseconds: 200)),
              curve: Motion.easeOut,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                onChanged: onChanged,
                onSubmitted: (_) => onSubmitted(),
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.sentences,
                style: theme.textTheme.bodyLarge?.copyWith(
                  decoration: done ? TextDecoration.lineThrough : null,
                ),
                decoration: const InputDecoration(
                  hintText: 'Madde',
                  isDense: true,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Maddeyi sil',
            icon: const Icon(Icons.close, size: 20),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
