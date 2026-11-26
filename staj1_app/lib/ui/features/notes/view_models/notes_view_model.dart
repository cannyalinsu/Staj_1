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

  /// Seçili klasör. `null` ise "Tüm notlar" gösterilir.
  int? _selectedFolderId;
  int? get selectedFolderId => _selectedFolderId;

  Folder? get selectedFolder =>
      _folders.where((f) => f.id == _selectedFolderId).firstOrNull;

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
        _noteRepository.getNotes(folderId: _selectedFolderId, query: _query),
      ).wait;
      if (_disposed || generation != _loadGeneration) return;
      _folders = results.$1;
      _notes = results.$2;
      _error = null;

      // Seçili klasör silindiyse "Tüm notlar"a dön.
      if (_selectedFolderId != null && selectedFolder == null) {
        _selectedFolderId = null;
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
    if (folderId == _selectedFolderId) return;
    _selectedFolderId = folderId;
    load();
  }

  void setQuery(String query) {
    if (query == _query) return;
    _query = query;
    load();
  }

  Future<void> deleteNote(Note note) => _noteRepository.deleteNote(note.id!);

  Future<void> restoreNote(Note note) => _noteRepository.restoreNote(note);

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
