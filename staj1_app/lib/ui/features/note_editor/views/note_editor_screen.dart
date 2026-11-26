import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/drawing.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/date_format.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/drawing_preview.dart';
import '../view_models/note_editor_view_model.dart';

/// Not yazma / düzenleme ekranı. Değişiklikler otomatik kaydedilir.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, required this.createViewModel});

  /// ViewModel'i oluşturan fonksiyon. Ekran onu bir kez çağırır ve
  /// ekran kapanınca kendisi kapatır.
  final NoteEditorViewModel Function() createViewModel;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _contentFocus = FocusNode();

  late final NoteEditorViewModel _vm = widget.createViewModel();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _vm.load();
    final note = _vm.note;
    if (!mounted || note == null) return;
    _titleController.text = note.title;
    _contentController.text = note.content;
    // Yeni notta klavye direkt açılsın.
    if (_vm.isNew) _contentFocus.requestFocus();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _contentFocus.dispose();
    // Ekran hangi yolla kapanırsa kapansın (geri tuşu, hareket...)
    // son değişiklikler kaydedilir.
    final vm = _vm;
    unawaited(vm.close().whenComplete(vm.dispose));
    super.dispose();
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Not silinsin mi?',
      message: 'Bu işlem geri alınamaz.',
      confirmLabel: 'Sil',
    );
    if (!confirmed) return;
    await _vm.delete();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openDrawing() async {
    FocusScope.of(context).unfocus(); // klavyeyi kapat
    final result = await context.push<Drawing?>(
      Routes.drawing,
      extra: _vm.note?.drawing,
    );
    if (!mounted) return;
    _vm.setDrawing(result);
  }

  Future<void> _removeDrawing() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'El yazısı kaldırılsın mı?',
      message: 'Bu nottaki çizim silinir.',
      confirmLabel: 'Kaldır',
    );
    if (confirmed) _vm.setDrawing(null);
  }

  Future<void> _pickFolder() async {
    // "Klasörsüz" seçeneği için -1 kullanılıyor; null "vazgeçti" demek.
    const noFolder = -1;
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('Klasörsüz'),
              selected: _vm.note?.folderId == null,
              onTap: () => Navigator.of(context).pop(noFolder),
            ),
            for (final folder in _vm.folders)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(folder.name),
                selected: _vm.note?.folderId == folder.id,
                onTap: () => Navigator.of(context).pop(folder.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) _vm.setFolder(picked == noFolder ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        if (_vm.isLoading) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (_vm.notFound) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Bu not bulunamadı.')),
          );
        }

        final note = _vm.note!;
        final folderName =
            _vm.folders.where((f) => f.id == note.folderId).firstOrNull?.name;
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(
            actions: [
              if (_vm.folders.isNotEmpty)
                TextButton.icon(
                  onPressed: _pickFolder,
                  icon: const Icon(Icons.folder_outlined),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      folderName ?? 'Klasör seç',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              IconButton(
                tooltip: note.drawing == null ? 'El yazısı ekle' : 'El yazısını düzenle',
                icon: const Icon(Icons.draw_outlined),
                onPressed: _openDrawing,
              ),
              IconButton(
                tooltip: 'Notu sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              TextField(
                controller: _titleController,
                onChanged: _vm.updateTitle,
                style: theme.textTheme.headlineSmall,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _contentFocus.requestFocus(),
                decoration: const InputDecoration(hintText: 'Başlık'),
              ),
              Text(
                'Düzenlendi: ${formatNoteDate(note.updatedAt)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (note.drawing != null) ...[
                const SizedBox(height: 8),
                _DrawingSection(
                  drawing: note.drawing!,
                  onEdit: _openDrawing,
                  onRemove: _removeDrawing,
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _contentController,
                focusNode: _contentFocus,
                onChanged: _vm.updateContent,
                style: theme.textTheme.bodyLarge,
                maxLines: null,
                minLines: note.drawing == null ? 12 : 4,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Notunu yaz...'),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Nottaki el yazısının önizlemesi: dokununca düzenlenir.
class _DrawingSection extends StatelessWidget {
  const _DrawingSection({
    required this.drawing,
    required this.onEdit,
    required this.onRemove,
  });

  final Drawing drawing;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Material(
          elevation: 1,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onEdit,
            child: Semantics(
              label: 'El yazısı. Düzenlemek için dokun.',
              child: DrawingPreview(drawing: drawing, maxHeight: 360),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton.filledTonal(
            tooltip: 'El yazısını kaldır',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ),
      ],
    );
  }
}
