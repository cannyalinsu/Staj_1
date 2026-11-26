import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';

/// Notun etiketleri (#ödev gibi) ve "Etiket ekle" düğmesi.
class TagChips extends StatelessWidget {
  const TagChips({
    super.key,
    required this.tags,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> tags;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final tag in tags)
          InputChip(
            label: Text('#$tag'),
            visualDensity: VisualDensity.compact,
            onDeleted: () => onRemove(tag),
            deleteButtonTooltipMessage: '#$tag etiketini kaldır',
          ),
        ActionChip(
          avatar: const Icon(Icons.sell_outlined, size: 18),
          label: const Text('Etiket ekle'),
          visualDensity: VisualDensity.compact,
          onPressed: onAdd,
        ),
      ],
    );
  }
}

/// Etiket adı soran diyalog; daha önce kullanılan etiketleri öneri olarak
/// gösterir. Seçilen/yazılan etiketi döndürür, vazgeçilirse `null`.
Future<String?> showAddTagDialog(
  BuildContext context, {
  required List<String> suggestions,
  required List<String> existing,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) =>
        _AddTagDialog(suggestions: suggestions, existing: existing),
  );
}

class _AddTagDialog extends StatefulWidget {
  const _AddTagDialog({required this.suggestions, required this.existing});

  final List<String> suggestions;
  final List<String> existing;

  @override
  State<_AddTagDialog> createState() => _AddTagDialogState();
}

class _AddTagDialogState extends State<_AddTagDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit([String? value]) {
    final tag = normalizeTag(value ?? _controller.text);
    if (tag != null) Navigator.of(context).pop(tag);
  }

  @override
  Widget build(BuildContext context) {
    final typed = _controller.text.trim().replaceFirst('#', '').toLowerCase();
    final existing = widget.existing.map((t) => t.toLowerCase()).toSet();
    final matches = widget.suggestions
        .where((t) => !existing.contains(t.toLowerCase()))
        .where((t) => typed.isEmpty || t.toLowerCase().contains(typed))
        .take(8)
        .toList();

    return AlertDialog(
      title: const Text('Etiket ekle'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 30,
            decoration: const InputDecoration(
              prefixText: '#',
              hintText: 'ör. ödev',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          if (matches.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in matches)
                  ActionChip(
                    label: Text('#$tag'),
                    onPressed: () => _submit(tag),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: normalizeTag(_controller.text) == null ? null : _submit,
          child: const Text('Ekle'),
        ),
      ],
    );
  }
}
