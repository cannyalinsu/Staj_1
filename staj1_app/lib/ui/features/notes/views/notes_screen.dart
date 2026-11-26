import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../domain/models/note.dart';
import '../../../../routing/routes.dart';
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

  void _newNote() => context.push(Routes.newNote(folderId: _vm.selectedFolderId));

  Future<void> _deleteNote(Note note) async {
    final messenger = ScaffoldMessenger.of(context);
    await _vm.deleteNote(note);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Not silindi'),
        action: SnackBarAction(
          label: 'Geri al',
          onPressed: () => _vm.restoreNote(note),
        ),
      ));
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
              selectedFolderId: _vm.selectedFolderId,
              onSelect: _vm.selectFolder,
              onCreateFolder: _createFolder,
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
    return AppBar(
      title: Text(folder?.name ?? 'Tüm notlar'),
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
            _MenuAction.theme => _showThemePicker(),
          },
          itemBuilder: (context) => [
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
          ],
        ),
      ],
    );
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
    if (_vm.error != null) {
      return _EmptyState(
        icon: Icons.error_outline,
        message: 'Notlar yüklenemedi.',
        action: TextButton(onPressed: _vm.load, child: const Text('Tekrar dene')),
      );
    }
    if (_vm.notes.isEmpty) {
      return _vm.isSearching
          ? _EmptyState(
              icon: Icons.search_off,
              message: '"${_vm.query.trim()}" için sonuç yok.',
            )
          : const _EmptyState(
              icon: Icons.sticky_note_2_outlined,
              message: 'Henüz not yok.\nİlk notunu yazmak için "Yeni not"a dokun.',
            );
    }

    final showFolder = _vm.selectedFolderId == null;
    return ListView.separated(
      // FAB son notun üstünü kapatmasın diye altta boşluk.
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _vm.notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final note = _vm.notes[index];
        return Dismissible(
          key: ValueKey(note.id),
          direction: DismissDirection.endToStart,
          background: const _DeleteBackground(),
          onDismissed: (_) => _deleteNote(note),
          child: NoteCard(
            note: note,
            folderName: showFolder ? _vm.folderName(note.folderId) : null,
            onTap: () => _openNote(note),
          ),
        );
      },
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
                RadioListTile(value: ThemeMode.system, title: Text('Sistem ayarı')),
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

enum _MenuAction { renameFolder, deleteFolder, theme }

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: color),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: color),
            ),
            if (action != null) ...[const SizedBox(height: 8), action!],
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
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(Icons.delete_outline, color: colors.onErrorContainer),
    );
  }
}
