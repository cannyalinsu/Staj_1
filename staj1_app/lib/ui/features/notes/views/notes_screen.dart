import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/services/backup_service.dart';
import '../../../../domain/models/note.dart';
import '../../../../utils/date_format.dart';
import '../../../../routing/routes.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/themes/motion.dart';
import '../../../core/view_models/theme_view_model.dart';
import '../../../core/widgets/dialogs.dart';
import '../view_models/notes_view_model.dart';
import 'folder_drawer.dart';
import 'note_card.dart';

/// Ana ekran: notların listesi, arama ve klasör menüsü.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key, required this.createViewModel});

  /// ViewModel'i oluşturan fonksiyon. Ekran onu bir kez çağırır ve
  /// ekran kapanınca kendisi dispose eder.
  final NotesViewModel Function() createViewModel;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _searchController = TextEditingController();
  bool _searchOpen = false;

  late final NotesViewModel _vm = widget.createViewModel();

  @override
  void initState() {
    super.initState();
    _vm.load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _openSearch() => setState(() => _searchOpen = true);

  void _closeSearch() {
    setState(() => _searchOpen = false);
    _searchController.clear();
    _vm.setQuery('');
  }

  void _openNote(Note note) => context.push(Routes.note(note.id!));

  void _newNote() => context.push(
    Routes.newNote(folderId: _vm.selectedFolderId, tag: _vm.selectedTag),
  );

  /// Uzun basınca: sabitle / sabitlemeyi kaldır, sil.
  Future<void> _showNoteActions(Note note) async {
    final action = await showModalBottomSheet<_NoteAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                note.isPinned ? Icons.push_pin_outlined : Icons.push_pin,
              ),
              title: Text(note.isPinned ? 'Sabitlemeyi kaldır' : 'Sabitle'),
              onTap: () => Navigator.of(context).pop(_NoteAction.pin),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Sil'),
              onTap: () => Navigator.of(context).pop(_NoteAction.delete),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case _NoteAction.pin:
        await _vm.togglePinned(note);
      case _NoteAction.delete:
        await _deleteNote(note);
      case null:
        break;
    }
  }

  Future<void> _renameTag() async {
    final tag = _vm.selectedTag;
    if (tag == null) return;
    final name = await showTextInputDialog(
      context,
      title: 'Etiketi yeniden adlandır',
      confirmLabel: 'Kaydet',
      maxLength: 30,
      initialValue: tag,
    );
    if (name != null) await _vm.renameTag(tag, name);
  }

  Future<void> _deleteTag() async {
    final tag = _vm.selectedTag;
    if (tag == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '#$tag silinsin mi?',
      message: 'Etiket tüm notlardan kaldırılır; notlar silinmez.',
      confirmLabel: 'Sil',
    );
    if (confirmed) await _vm.deleteTag(tag);
  }

  Future<void> _deleteNote(Note note) async {
    final messenger = ScaffoldMessenger.of(context);
    await _vm.deleteNote(note);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Not silindi'),
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () => _vm.restoreNote(note),
          ),
        ),
      );
  }

  Future<void> _createFolder() async {
    final name = await showTextInputDialog(
      context,
      title: 'Yeni klasör',
      confirmLabel: 'Oluştur',
      hintText: 'ör. Matematik',
    );
    if (name != null) await _vm.createFolder(name);
  }

  Future<void> _renameFolder() async {
    final folder = _vm.selectedFolder;
    if (folder == null) return;
    final name = await showTextInputDialog(
      context,
      title: 'Klasörü yeniden adlandır',
      confirmLabel: 'Kaydet',
      initialValue: folder.name,
    );
    if (name != null) await _vm.renameFolder(folder.id!, name);
  }

  Future<void> _deleteFolder() async {
    final folder = _vm.selectedFolder;
    if (folder == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '"${folder.name}" silinsin mi?',
      message: 'Klasördeki notlar silinmez, "Tüm notlar" altında kalır.',
      confirmLabel: 'Sil',
    );
    if (confirmed) await _vm.deleteFolder(folder.id!);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return PopScope(
          // Arama açıkken geri tuşu önce aramayı kapatsın.
          canPop: !_searchOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _closeSearch();
          },
          child: Scaffold(
            appBar: _searchOpen ? _buildSearchBar() : _buildAppBar(),
            drawer: FolderDrawer(
              folders: _vm.folders,
              tags: _vm.tags,
              selectedFolderId: _vm.selectedFolderId,
              selectedTag: _vm.selectedTag,
              onSelectFolder: _vm.selectFolder,
              onSelectTag: _vm.selectTag,
              onCreateFolder: _createFolder,
              onOpenTrash: () => context.push(Routes.trash),
            ),
            body: _buildBody(),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _newNote,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Yeni not'),
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final folder = _vm.selectedFolder;
    final tag = _vm.selectedTag;
    return AppBar(
      actions: [
        IconButton(
          tooltip: 'Ara',
          icon: const Icon(Icons.search),
          onPressed: _openSearch,
        ),
        PopupMenuButton<_MenuAction>(
          tooltip: 'Diğer',
          onSelected: (action) => switch (action) {
            _MenuAction.renameFolder => _renameFolder(),
            _MenuAction.deleteFolder => _deleteFolder(),
            _MenuAction.renameTag => _renameTag(),
            _MenuAction.deleteTag => _deleteTag(),
            _MenuAction.theme => _showThemePicker(),
            _MenuAction.backup => _backup(),
            _MenuAction.restore => _restoreBackup(),
          },
          itemBuilder: (context) => [
            if (tag != null) ...[
              const PopupMenuItem(
                value: _MenuAction.renameTag,
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Etiketi yeniden adlandır'),
                ),
              ),
              const PopupMenuItem(
                value: _MenuAction.deleteTag,
                child: ListTile(
                  leading: Icon(Icons.label_off_outlined),
                  title: Text('Etiketi sil'),
                ),
              ),
              const PopupMenuDivider(),
            ],
            if (folder != null) ...[
              const PopupMenuItem(
                value: _MenuAction.renameFolder,
                child: ListTile(
                  leading: Icon(Icons.drive_file_rename_outline),
                  title: Text('Klasörü yeniden adlandır'),
                ),
              ),
              const PopupMenuItem(
                value: _MenuAction.deleteFolder,
                child: ListTile(
                  leading: Icon(Icons.folder_delete_outlined),
                  title: Text('Klasörü sil'),
                ),
              ),
              const PopupMenuDivider(),
            ],
            const PopupMenuItem(
              value: _MenuAction.theme,
              child: ListTile(
                leading: Icon(Icons.palette_outlined),
                title: Text('Tema'),
              ),
            ),
            const PopupMenuItem(
              value: _MenuAction.backup,
              child: ListTile(
                leading: Icon(Icons.ios_share),
                title: Text('Yedekle'),
              ),
            ),
            const PopupMenuItem(
              value: _MenuAction.restore,
              child: ListTile(
                leading: Icon(Icons.settings_backup_restore),
                title: Text('Yedekten geri yükle'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---- Yedekleme ----

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Tüm notları zip yapıp paylaşım menüsünü açar; kullanıcı Drive'a,
  /// dosyalara ya da başka bir uygulamaya kaydeder.
  Future<void> _backup() async {
    final service = context.read<BackupService>();
    try {
      final dir = await getTemporaryDirectory();
      final file = await service.export(dir);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          title: 'Notlarım yedeği',
          subject: 'Notlarım yedeği',
        ),
      );
    } catch (_) {
      if (mounted) _showMessage('Yedek oluşturulamadı.');
    }
  }

  Future<void> _restoreBackup() async {
    final service = context.read<BackupService>();
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (picked.isEmpty) return;
      final bytes = <int>[];
      await for (final chunk in picked.first.readAsByteStream()) {
        bytes.addAll(chunk);
      }
      final result = await service.restore(bytes);
      if (!mounted) return;
      _showMessage(
        result.added == 0 && result.skipped > 0
            ? 'Yedekteki ${result.skipped} not zaten vardı, yeni not eklenmedi.'
            : '${result.added} not geri yüklendi'
                  '${result.skipped > 0 ? ' (${result.skipped} not zaten vardı)' : ''}.',
      );
    } on InvalidBackupException catch (e) {
      if (mounted) _showMessage(e.toString());
    } catch (_) {
      if (mounted) _showMessage('Yedek geri yüklenemedi.');
    }
  }

  PreferredSizeWidget _buildSearchBar() {
    return AppBar(
      leading: IconButton(
        tooltip: 'Aramayı kapat',
        icon: const Icon(Icons.arrow_back),
        onPressed: _closeSearch,
      ),
      title: TextField(
        controller: _searchController,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(hintText: 'Notlarda ara'),
        onChanged: _vm.setQuery,
      ),
      actions: [
        if (_searchController.text.isNotEmpty)
          IconButton(
            tooltip: 'Temizle',
            icon: const Icon(Icons.close),
            onPressed: () {
              _searchController.clear();
              _vm.setQuery('');
            },
          ),
      ],
    );
  }

  Widget _buildBody() {
    if (_vm.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final p = NotesPalette.of(context);
    final theme = Theme.of(context);
    final showFolder = _vm.selectedFolderId == null;
    final pinned = _vm.notes.where((n) => n.isPinned).toList();
    final others = _vm.notes.where((n) => !n.isPinned).toList();

    final heading = _vm.selectedTag != null
        ? '#${_vm.selectedTag}'
        : _vm.selectedFolder?.name ?? 'Notlarım';

    return CustomScrollView(
      slivers: [
        // Başlık: tarih satırı + büyük serif başlık + not sayısı.
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatLongDate(DateTime.now()),
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: Text(
                    heading,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineLarge,
                  ),
                ),
                if (!_vm.isLoading && _vm.error == null)
                  Text(
                    _vm.isSearching
                        ? '"${_vm.query.trim()}" için ${_vm.notes.length} sonuç'
                        : '${_vm.notes.length} not',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: p.inkMuted,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_vm.folders.isNotEmpty || _vm.tags.isNotEmpty)
          SliverToBoxAdapter(child: _FilterBar(viewModel: _vm)),
        if (_vm.error != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyState(
              icon: Icons.error_outline,
              message: 'Notlar yüklenemedi.',
              action: TextButton(
                onPressed: _vm.load,
                child: const Text('Tekrar dene'),
              ),
            ),
          )
        else if (_vm.notes.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _vm.isSearching
                ? _EmptyState(
                    icon: Icons.search_off,
                    message: 'Bu aramayla eşleşen not yok.',
                  )
                : _EmptyState(
                    icon: Icons.edit_note,
                    message: 'Boş bir sayfa.\nİlk notunu yazarak başla.',
                    action: FilledButton.icon(
                      onPressed: _newNote,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('İlk notunu yaz'),
                    ),
                  ),
          )
        else ...[
          // İlk not sabitlenince bölüm aniden belirmesin, açılarak gelsin.
          SliverToBoxAdapter(
            child: Reveal(
              child: pinned.isEmpty
                  ? null
                  : Column(
                      key: const ValueKey('pinned'),
                      children: [
                        const _SectionHeader('Sabitlenmiş'),
                        SizedBox(
                          // Yazı büyütülünce kart da büyüsün; yoksa özet metin kesilir.
                          height: MediaQuery.textScalerOf(context)
                              .scale(170)
                              .clamp(170, 360),
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                            itemCount: pinned.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, i) => PinnedNote(
                              note: pinned[i],
                              onTap: () => _openNote(pinned[i]),
                              onLongPress: () => _showNoteActions(pinned[i]),
                            ),
                          ),
                        ),
                        if (others.isNotEmpty)
                          const _SectionHeader('Diğer notlar'),
                      ],
                    ),
            ),
          ),
          SliverList.separated(
            itemCount: others.length,
            separatorBuilder: (_, _) =>
                const Divider(indent: 20, endIndent: 20),
            itemBuilder: (context, index) {
              final note = others[index];
              return Dismissible(
                key: ValueKey(note.id),
                direction: DismissDirection.endToStart,
                background: const _DeleteBackground(),
                onDismissed: (_) => _deleteNote(note),
                child: NoteRow(
                  note: note,
                  folderName: showFolder ? _vm.folderName(note.folderId) : null,
                  onTap: () => _openNote(note),
                  onLongPress: () => _showNoteActions(note),
                ),
              );
            },
          ),
          // FAB son notun üstünü kapatmasın.
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ],
    );
  }

  void _showThemePicker() {
    final themeVm = context.read<ThemeViewModel>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListenableBuilder(
        listenable: themeVm,
        builder: (context, _) => RadioGroup<ThemeMode>(
          groupValue: themeVm.themeMode,
          onChanged: (mode) {
            if (mode != null) themeVm.setThemeMode(mode);
          },
          child: const SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile(
                  value: ThemeMode.system,
                  title: Text('Sistem ayarı'),
                ),
                RadioListTile(value: ThemeMode.light, title: Text('Açık')),
                RadioListTile(value: ThemeMode.dark, title: Text('Koyu')),
                SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _MenuAction {
  renameFolder,
  deleteFolder,
  renameTag,
  deleteTag,
  theme,
  backup,
  restore,
}

enum _NoteAction { pin, delete }

/// Bölüm başlığı: küçük, harf aralıklı bilgi yazısı.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.labelMedium),
      ),
    );
  }
}

/// Klasör ve etiketler arasında hızlı geçiş: yatay kaydırılan filtreler.
class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.viewModel});

  final NotesViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final nothingSelected =
        vm.selectedFolderId == null && vm.selectedTag == null;
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          ChoiceChip(
            label: const Text('Tümü'),
            selected: nothingSelected,
            showCheckmark: false,
            onSelected: (_) => vm.selectFolder(null),
          ),
          for (final folder in vm.folders) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: const Icon(Icons.folder_outlined, size: 16),
              label: Text(folder.name),
              selected: vm.selectedFolderId == folder.id,
              showCheckmark: false,
              onSelected: (_) => vm.selectFolder(folder.id),
            ),
          ],
          for (final tag in vm.tags) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text('#$tag'),
              selected: vm.selectedTag == tag,
              showCheckmark: false,
              onSelected: (_) => vm.selectTag(tag),
            ),
          ],
        ],
      ),
    );
  }
}

/// İlk kullanım / boş sonuç ekranı.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = NotesPalette.of(context);
    // Nadir bir an (ilk kullanım): hafif büyüyerek ve solarak gelir.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.entrance),
      curve: Motion.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: p.inkMuted),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: p.inkMuted,
                height: 1.4,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      color: colors.errorContainer,
      child: Icon(Icons.delete_outline, color: colors.onErrorContainer),
    );
  }
}
