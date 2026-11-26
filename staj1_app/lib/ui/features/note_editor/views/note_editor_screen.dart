import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/image_picker_service.dart';
import '../../../../domain/models/drawing.dart';
import '../../../../domain/models/note.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/date_format.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/drawing_preview.dart';
import '../../image_viewer/views/image_viewer_screen.dart';
import '../view_models/note_editor_view_model.dart';
import 'checklist_section.dart';
import 'image_strip.dart';
import 'tag_editor.dart';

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

  /// Yeni eklenen yapılacak maddesi; ekran ona odaklanır.
  String? _focusChecklistItem;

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

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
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

  // ---- El yazısı ----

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

  // ---- Yapılacaklar ----

  void _addChecklist() {
    setState(() => _focusChecklistItem = _vm.addChecklistItem());
  }

  // ---- Fotoğraflar ----

  Future<void> _addImage(PhotoSource source) async {
    FocusScope.of(context).unfocus();
    try {
      await _vm.addImage(source);
    } on PlatformException catch (e) {
      if (!mounted) return;
      _showMessage(
        e.code.contains('access_denied')
            ? (source == PhotoSource.camera
                  ? 'Kamera izni verilmedi.'
                  : 'Galeri izni verilmedi.')
            : 'Fotoğraf eklenemedi.',
      );
    } catch (_) {
      if (mounted) _showMessage('Fotoğraf eklenemedi.');
    }
  }

  void _openImage(int index) {
    final images = _vm.note?.images ?? const [];
    context.push(
      Routes.imageViewer,
      extra: ImageViewerArgs(images: images, initialIndex: index),
    );
  }

  Future<void> _removeImage(String name) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Fotoğraf kaldırılsın mı?',
      message: 'Fotoğraf bu nottan çıkarılır.',
      confirmLabel: 'Kaldır',
    );
    if (confirmed) _vm.removeImage(name);
  }

  // ---- Etiketler ----

  Future<void> _addTag() async {
    final tag = await showAddTagDialog(
      context,
      suggestions: _vm.allTags,
      existing: _vm.note?.tags ?? const [],
    );
    if (tag != null) _vm.addTag(tag);
  }

  // ---- Klasör ----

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
        final folderName = _vm.folders
            .where((f) => f.id == note.folderId)
            .firstOrNull
            ?.name;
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
                tooltip: note.isPinned ? 'Sabitlemeyi kaldır' : 'Sabitle',
                isSelected: note.isPinned,
                icon: const Icon(Icons.push_pin_outlined),
                selectedIcon: const Icon(Icons.push_pin),
                onPressed: _vm.togglePinned,
              ),
              IconButton(
                tooltip: 'Notu sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
            ],
          ),
          // Araç çubuğu gövdenin altında: klavye açılınca onun hemen üstüne
          // çıkar (bottomNavigationBar klavyenin arkasında kalırdı).
          body: Column(
            children: [
              Expanded(child: _buildContent(note, theme)),
              _EditorToolbar(
                isAddingImage: _vm.isAddingImage,
                hasDrawing: note.drawing != null,
                onChecklist: _addChecklist,
                onCamera: () => _addImage(PhotoSource.camera),
                onGallery: () => _addImage(PhotoSource.gallery),
                onDrawing: _openDrawing,
                onTag: _addTag,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildContent(Note note, ThemeData theme) {
    final hasAttachments =
        note.drawing != null ||
        note.images.isNotEmpty ||
        note.checklist.isNotEmpty;
    return ListView(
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
        if (note.tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          TagChips(tags: note.tags, onAdd: _addTag, onRemove: _vm.removeTag),
        ],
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
        if (note.images.isNotEmpty || _vm.isAddingImage) ...[
          const SizedBox(height: 8),
          if (_vm.isAddingImage) const LinearProgressIndicator(),
          ImageStrip(
            images: note.images,
            onOpen: _openImage,
            onRemove: _removeImage,
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: _contentController,
          focusNode: _contentFocus,
          onChanged: _vm.updateContent,
          style: theme.textTheme.bodyLarge,
          maxLines: null,
          minLines: hasAttachments ? 3 : 12,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Notunu yaz...'),
        ),
        if (note.checklist.isNotEmpty) ...[
          const SizedBox(height: 8),
          ChecklistSection(
            items: note.checklist,
            focusItemId: _focusChecklistItem,
            onChanged: _vm.updateChecklistItem,
            onToggle: _vm.toggleChecklistItem,
            onRemove: _vm.removeChecklistItem,
            onReorder: _vm.reorderChecklist,
            onAddAfter: (afterId) => _vm.addChecklistItem(afterId: afterId),
          ),
        ],
      ],
    );
  }
}

/// Alttaki araç çubuğu: nota yeni içerik türleri ekler.
class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({
    required this.isAddingImage,
    required this.hasDrawing,
    required this.onChecklist,
    required this.onCamera,
    required this.onGallery,
    required this.onDrawing,
    required this.onTag,
  });

  final bool isAddingImage;
  final bool hasDrawing;
  final VoidCallback onChecklist;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onDrawing;
  final VoidCallback onTag;

  @override
  Widget build(BuildContext context) {
    return BottomAppBar(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          IconButton(
            tooltip: 'Yapılacak ekle',
            icon: const Icon(Icons.checklist),
            onPressed: onChecklist,
          ),
          IconButton(
            tooltip: 'Fotoğraf çek',
            icon: const Icon(Icons.photo_camera_outlined),
            onPressed: isAddingImage ? null : onCamera,
          ),
          IconButton(
            tooltip: 'Galeriden ekle',
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: isAddingImage ? null : onGallery,
          ),
          IconButton(
            tooltip: hasDrawing ? 'El yazısını düzenle' : 'El yazısı ekle',
            icon: const Icon(Icons.draw_outlined),
            onPressed: onDrawing,
          ),
          IconButton(
            tooltip: 'Etiket ekle',
            icon: const Icon(Icons.sell_outlined),
            onPressed: onTag,
          ),
        ],
      ),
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
