import 'package:flutter/foundation.dart';

import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../domain/models/folder.dart';
import '../../../../domain/models/note.dart';

/// Ana ekranın (not listesi + klasör menüsü) durumunu yönetir.
class NotesViewModel extends ChangeNotifier {
  NotesViewModel({
    required this._noteRepository,
    required this._folderRepository,
  }) {
    // Notlar veya klasörler başka bir ekranda değişirse listeyi yenile.
    _noteRepository.addListener(load);
    _folderRepository.addListener(load);
  }

  final NoteRepository _noteRepository;
  final FolderRepository _folderRepository;

  List<Note> _notes = const [];
  List<Note> get notes => _notes;

  List<Folder> _folders = const [];
  List<Folder> get folders => _folders;

  List<String> _tags = const [];
  List<String> get tags => _tags;

  /// Seçili klasör. Klasör ve etiket ikisi de `null` ise "Tüm notlar".
  int? _selectedFolderId;
  int? get selectedFolderId => _selectedFolderId;

  Folder? get selectedFolder =>
      _folders.where((f) => f.id == _selectedFolderId).firstOrNull;

  /// Seçili etiket (klasörle aynı anda seçilemez).
  String? _selectedTag;
  String? get selectedTag => _selectedTag;

  bool get hasPinned => _notes.any((n) => n.isPinned);

  String _query = '';
  String get query => _query;
  bool get isSearching => _query.trim().isNotEmpty;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  Object? _error;
  Object? get error => _error;

  bool _disposed = false;

  /// Peş peşe gelen yüklemelerde sadece en sonuncunun sonucu kullanılır.
  int _loadGeneration = 0;

  String? folderName(int? folderId) =>
      _folders.where((f) => f.id == folderId).firstOrNull?.name;

  Future<void> load() async {
    final generation = ++_loadGeneration;
    try {
      final results = await (
        _folderRepository.getFolders(),
        _noteRepository.getNotes(
          folderId: _selectedFolderId,
          tag: _selectedTag,
          query: _query,
        ),
        _noteRepository.getTags(),
      ).wait;
      if (_disposed || generation != _loadGeneration) return;
      _folders = results.$1;
      _notes = results.$2;
      _tags = results.$3;
      _error = null;

      // Seçili klasör veya etiket silindiyse "Tüm notlar"a dön.
      final folderGone = _selectedFolderId != null && selectedFolder == null;
      final tagGone =
          _selectedTag != null &&
          !_tags.any((t) => t.toLowerCase() == _selectedTag!.toLowerCase());
      if (folderGone || tagGone) {
        _selectedFolderId = null;
        _selectedTag = null;
        await load();
        return;
      }
    } catch (e) {
      if (_disposed || generation != _loadGeneration) return;
      _error = e;
    }
    _isLoading = false;
    notifyListeners();
  }

  void selectFolder(int? folderId) {
    if (folderId == _selectedFolderId && _selectedTag == null) return;
    _selectedFolderId = folderId;
    _selectedTag = null;
    load();
  }

  void selectTag(String tag) {
    if (tag == _selectedTag) return;
    _selectedTag = tag;
    _selectedFolderId = null;
    load();
  }

  void setQuery(String query) {
    if (query == _query) return;
    _query = query;
    load();
  }

  Future<void> deleteNote(Note note) => _noteRepository.deleteNote(note.id!);

  Future<void> restoreNote(Note note) => _noteRepository.restoreNote(note);

  /// Sabitleme içeriği değiştirmez, bu yüzden düzenlenme tarihi aynı kalır.
  Future<void> togglePinned(Note note) =>
      _noteRepository.saveNote(note.copyWith(isPinned: !note.isPinned));

  Future<void> renameTag(String from, String to) async {
    // Seçimi depodan ÖNCE güncelle: depo değişince liste hemen yenilenir ve
    // eski ad bulunamazsa ekran "Tüm notlar"a atlardı.
    if (_selectedTag == from) _selectedTag = normalizeTag(to) ?? from;
    await _noteRepository.renameTag(from, to);
  }

  Future<void> deleteTag(String name) => _noteRepository.deleteTag(name);

  Future<void> createFolder(String name) async {
    final folder = await _folderRepository.createFolder(name);
    selectFolder(folder.id);
  }

  Future<void> renameFolder(int id, String name) =>
      _folderRepository.renameFolder(id, name);

  Future<void> deleteFolder(int id) => _folderRepository.deleteFolder(id);

  @override
  void dispose() {
    _disposed = true;
    _noteRepository.removeListener(load);
    _folderRepository.removeListener(load);
    super.dispose();
  }
}
