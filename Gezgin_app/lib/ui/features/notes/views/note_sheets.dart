import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/speech_service.dart';
import '../../../../domain/models/field_note.dart';
import '../../../core/themes/app_theme.dart';
import '../view_models/note_editor_view_model.dart';

/// Not yazma paneli. Kaydedilirse metni döner.
Future<String?> showNoteEditor(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _NoteEditor(),
);

class _NoteEditor extends StatefulWidget {
  const _NoteEditor();

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final _vm = NoteEditorViewModel(context.read<SpeechService>());
  final _text = TextEditingController();

  @override
  void dispose() {
    _vm.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onHeard(String value) {
    _text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: ListenableBuilder(
        listenable: _vm,
        builder: (context, _) {
          final status = switch ((_vm.listening, _vm.speechAvailable)) {
            (true, _) => 'Dinliyorum… Bitince yeniden bas.',
            (_, false) => 'Bu cihazda sesle yazma kullanılamıyor.',
            _ => 'Konuşarak yazmak için mikrofona bas.',
          };
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Saha notu',
                style: TextStyle(
                  fontFamily: AppTheme.serif,
                  fontSize: 22,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                onChanged: _vm.setText,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Burada ne gördün?',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  IconButton.filled(
                    tooltip: _vm.listening ? 'Dinlemeyi durdur' : 'Sesle yaz',
                    style: IconButton.styleFrom(
                      backgroundColor: _vm.listening ? p.trail : p.ink,
                      foregroundColor: p.paper,
                      minimumSize: const Size(52, 52),
                    ),
                    onPressed: _vm.speechAvailable == false
                        ? null
                        : () => _vm.toggleListening(_onHeard),
                    icon: Icon(
                      _vm.listening ? Icons.stop_rounded : Icons.mic_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(status, style: TextStyle(color: p.inkSoft)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    final t = _text.text.trim();
                    if (t.isEmpty) return;
                    Navigator.pop(context, t);
                  },
                  icon: const Icon(Icons.push_pin_outlined),
                  label: const Text('Haritaya iğnele'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Not okuma paneli. Silinmek istenirse `true` döner.
Future<bool?> showNoteDetail(BuildContext context, FieldNote note) {
  final p = GezginPalette.of(context);
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('d MMMM y, HH:mm', 'tr').format(note.createdAt),
              style: TextStyle(color: p.inkSoft),
            ),
            const SizedBox(height: 10),
            Text(
              note.text,
              style: TextStyle(
                fontFamily: AppTheme.serif,
                fontSize: 19,
                height: 1.4,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Notu sil'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
