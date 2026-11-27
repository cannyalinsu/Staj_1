import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/services/image_picker_service.dart';
import '../../../../data/services/image_storage_service.dart';
import '../../../../data/services/note_export_service.dart';
import '../../../../data/services/reminder_service.dart';
import '../../../../domain/models/drawing.dart';
import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_pdf.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/date_format.dart';
import '../../../../utils/note_share_text.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/themes/motion.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/drawing_preview.dart';
import '../../image_viewer/views/image_viewer_screen.dart';
import '../view_models/note_editor_view_model.dart';
import 'checklist_section.dart';
import 'image_strip.dart';
import 'markup_text.dart';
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
  final _contentController = MarkupTextController();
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
      title: 'Not çöpe atılsın mı?',
      message: 'Not çöp kutusuna taşınır; 30 gün içinde geri getirebilirsin.',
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

  // ---- Paylaşma ----

  Future<void> _shareText() async {
    final note = _vm.note;
    if (note == null) return;
    final text = noteToShareText(note);
    if (text.isEmpty) {
      _showMessage('Paylaşılacak yazı yok.');
      return;
    }
    await SharePlus.instance.share(
      ShareParams(text: text, subject: note.title.trim()),
    );
  }

  Future<void> _sharePdf() async {
    final note = _vm.note;
    if (note == null) return;
    final exporter = context.read<NoteExportService>();
    try {
      final file = await exporter.exportPdf(note, await getTemporaryDirectory());
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: note.title.trim()),
      );
    } catch (_) {
      if (mounted) _showMessage('PDF oluşturulamadı.');
    }
  }

  /// Fotoğrafları ve ekli PDF'i olduğu gibi paylaşır.
  Future<void> _shareAttachments() async {
    final note = _vm.note;
    if (note == null) return;
    final images = context.read<ImageStorageService>();
    final pdfs = context.read<PdfStorageService>();
    final files = [
      for (final name in note.images) XFile(images.file(name).path),
      if (note.pdf case final pdf?) XFile(pdfs.file(pdf.file).path),
    ];
    await SharePlus.instance.share(
      ShareParams(files: files, subject: note.title.trim()),
    );
  }

  // ---- Hatırlatıcı ----

  Future<void> _pickReminder() async {
    FocusScope.of(context).unfocus();
    final reminders = context.read<ReminderService>();
    final now = DateTime.now();
    final current = _vm.note?.reminderAt;
    final start = current != null && current.isAfter(now)
        ? current
        : now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365 * 2)),
      helpText: 'Hatırlatıcı günü',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
      helpText: 'Hatırlatıcı saati',
    );
    if (time == null || !mounted) return;
    final at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!at.isAfter(DateTime.now())) {
      _showMessage('Geçmiş bir zaman seçildi.');
      return;
    }
    final allowed = await reminders.requestPermission();
    if (!mounted) return;
    _vm.setReminder(at);
    if (!allowed) {
      _showMessage('Bildirim izni verilmedi; hatırlatıcı bildirim göstermeyecek.');
    }
  }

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
              // Silme seyrek ve geri alınamaz: üst çubukta değil menüde dursun.
              PopupMenuButton<void>(
                tooltip: 'Diğer',
                itemBuilder: (context) => [
                  PopupMenuItem(
                    onTap: _shareText,
                    child: const ListTile(
                      leading: Icon(Icons.share_outlined),
                      title: Text('Metin olarak paylaş'),
                    ),
                  ),
                  PopupMenuItem(
                    onTap: _sharePdf,
                    child: const ListTile(
                      leading: Icon(Icons.picture_as_pdf_outlined),
                      title: Text('PDF olarak paylaş'),
                    ),
                  ),
                  if (note.images.isNotEmpty || note.pdf != null)
                    PopupMenuItem(
                      onTap: _shareAttachments,
                      child: const ListTile(
                        leading: Icon(Icons.attach_file),
                        title: Text('Ekleri paylaş'),
                      ),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    onTap: _delete,
                    child: const ListTile(
                      leading: Icon(Icons.delete_outline),
                      title: Text('Notu sil'),
                    ),
                  ),
                ],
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
                isAddingPdf: _vm.isAddingPdf,
                hasPdf: note.pdf != null,
                onPdf: note.pdf == null ? _attachPdf : _openPdf,
              ),
            ],
          ),
        );
      },
    );
  }

  // ---- PDF ----

  Future<void> _attachPdf() async {
    FocusScope.of(context).unfocus();
    try {
      await _vm.attachPdf();
    } catch (_) {
      if (mounted) _showMessage('PDF eklenemedi.');
    }
  }

  Future<void> _openPdf() async {
    final pdf = _vm.note?.pdf;
    if (pdf == null) return;
    FocusScope.of(context).unfocus();
    final result = await context.push<NotePdf>(Routes.pdfViewer, extra: pdf);
    if (!mounted || result == null) return;
    _vm.setPdf(result);
  }

  Future<void> _removePdf() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'PDF kaldırılsın mı?',
      message: 'PDF ve sayfalarına aldığın notlar bu nottan çıkarılır.',
      confirmLabel: 'Kaldır',
    );
    if (confirmed) _vm.removePdf();
  }

  Widget _buildContent(Note note, ThemeData theme) {
    final hasAttachments =
        note.drawing != null ||
        note.images.isNotEmpty ||
        note.checklist.isNotEmpty ||
        note.pdf != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        TextField(
          controller: _titleController,
          onChanged: _vm.updateTitle,
          style: theme.textTheme.headlineMedium,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _contentFocus.requestFocus(),
          decoration: const InputDecoration(hintText: 'Başlık'),
        ),
        Text(
          'DÜZENLENDİ ${formatNoteDate(note.updatedAt).toUpperCase()}',
          style: theme.textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: _ReminderChip(
            at: note.reminderAt,
            onPick: _pickReminder,
            onClear: () => _vm.setReminder(null),
          ),
        ),
        // Bölümler eklenip kalkarken içerik aşağı zıplamasın: Reveal ile
        // yükseklik ve opaklık yumuşakça değişir.
        Reveal(
          child: note.tags.isEmpty
              ? null
              : Padding(
                  key: const ValueKey('tags'),
                  padding: const EdgeInsets.only(top: 8),
                  child: TagChips(
                    tags: note.tags,
                    onAdd: _addTag,
                    onRemove: _vm.removeTag,
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Reveal(
          child: note.drawing == null
              ? null
              : Padding(
                  key: const ValueKey('drawing'),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: _DrawingSection(
                    drawing: note.drawing!,
                    onEdit: _openDrawing,
                    onRemove: _removeDrawing,
                  ),
                ),
        ),
        Reveal(
          child: (note.pdf == null && !_vm.isAddingPdf)
              ? null
              : Padding(
                  key: const ValueKey('pdf'),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      if (_vm.isAddingPdf) const LinearProgressIndicator(),
                      if (note.pdf case final pdf?)
                        _PdfSection(
                          pdf: pdf,
                          onOpen: _openPdf,
                          onRemove: _removePdf,
                        ),
                    ],
                  ),
                ),
        ),
        Reveal(
          child: (note.images.isEmpty && !_vm.isAddingImage)
              ? null
              : Padding(
                  key: const ValueKey('images'),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      if (_vm.isAddingImage) const LinearProgressIndicator(),
                      ImageStrip(
                        images: note.images,
                        onOpen: _openImage,
                        onRemove: _removeImage,
                      ),
                    ],
                  ),
                ),
        ),
        MarkupToolbar(
          controller: _contentController,
          onChanged: _vm.updateContent,
        ),
        TextField(
          controller: _contentController,
          focusNode: _contentFocus,
          onChanged: _vm.updateContent,
          inputFormatters: [ListContinuationFormatter()],
          style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
          maxLines: null,
          minLines: hasAttachments ? 3 : 12,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Notunu yaz...'),
        ),
        Reveal(
          child: note.checklist.isEmpty
              ? null
              : Padding(
                  key: const ValueKey('checklist'),
                  padding: const EdgeInsets.only(top: 8),
                  child: ChecklistSection(
                    items: note.checklist,
                    focusItemId: _focusChecklistItem,
                    onChanged: _vm.updateChecklistItem,
                    onToggle: _vm.toggleChecklistItem,
                    onRemove: _vm.removeChecklistItem,
                    onReorder: _vm.reorderChecklist,
                    onAddAfter: (afterId) =>
                        _vm.addChecklistItem(afterId: afterId),
                  ),
                ),
        ),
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
    required this.isAddingPdf,
    required this.hasPdf,
    required this.onPdf,
  });

  final bool isAddingImage;
  final bool hasDrawing;
  final VoidCallback onChecklist;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onDrawing;
  final VoidCallback onTag;
  final bool isAddingPdf;
  final bool hasPdf;
  final VoidCallback onPdf;

  @override
  Widget build(BuildContext context) {
    final p = NotesPalette.of(context);
    return DecoratedBox(
      // İçerikten ince bir çizgiyle ayrılan, düz araç çubuğu.
      decoration: BoxDecoration(
        color: p.sheet,
        border: Border(top: BorderSide(color: p.hairline)),
      ),
      child: BottomAppBar(
        color: Colors.transparent,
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
              tooltip: hasPdf ? 'PDF\'i aç' : 'PDF ekle',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: isAddingPdf ? null : onPdf,
            ),
            IconButton(
              tooltip: 'Etiket ekle',
              icon: const Icon(Icons.sell_outlined),
              onPressed: onTag,
            ),
          ],
        ),
      ),
    );
  }
}

/// Nota eklenmiş PDF: dokununca açılır.
class _PdfSection extends StatelessWidget {
  const _PdfSection({
    required this.pdf,
    required this.onOpen,
    required this.onRemove,
  });

  final NotePdf pdf;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final annotated = pdf.annotatedPageCount;
    return Card(
      child: ListTile(
        onTap: onOpen,
        leading: Icon(Icons.picture_as_pdf, color: colors.error, size: 32),
        title: Text(pdf.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          annotated == 0 ? 'Açmak için dokun' : '$annotated sayfada notun var',
        ),
        trailing: IconButton(
          tooltip: 'PDF\'i kaldır',
          icon: const Icon(Icons.close),
          onPressed: onRemove,
        ),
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
          // Gölge yerine ince kenar: kağıt üstüne yapıştırılmış sayfa hissi.
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: NotesPalette.of(context).hairline),
          ),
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

/// Hatırlatıcı: yoksa "Hatırlatıcı ekle", varsa zamanı ve kaldırma düğmesi.
class _ReminderChip extends StatelessWidget {
  const _ReminderChip({
    required this.at,
    required this.onPick,
    required this.onClear,
  });

  final DateTime? at;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final at = this.at;
    if (at == null) {
      return ActionChip(
        avatar: const Icon(Icons.alarm_add_outlined, size: 18),
        label: const Text('Hatırlatıcı ekle'),
        visualDensity: VisualDensity.compact,
        onPressed: onPick,
      );
    }
    final passed = !at.isAfter(DateTime.now());
    return InputChip(
      avatar: Icon(passed ? Icons.alarm_off : Icons.alarm, size: 18),
      label: Text(
        '${formatReminder(at)}${passed ? ' (geçti)' : ''}',
      ),
      visualDensity: VisualDensity.compact,
      onPressed: onPick,
      onDeleted: onClear,
      deleteButtonTooltipMessage: 'Hatırlatıcıyı kaldır',
    );
  }
}
