import 'package:staj1_app/data/repositories/folder_repository.dart';
import 'package:staj1_app/data/repositories/note_repository.dart';
import 'package:staj1_app/domain/models/folder.dart';
import 'package:staj1_app/domain/models/note.dart';
import 'package:staj1_app/utils/search_text.dart';

/// Testlerde veritabanı yerine kullanılan, bellekte çalışan not deposu.
class FakeNoteRepository extends NoteRepository {
  final Map<int, Note> notes = {};
  int _nextId = 1;
  int saveCount = 0;

  @override
  Future<List<Note>> getNotes({int? folderId, String query = ''}) async {
    final q = normalizeForSearch(query.trim());
    final result = notes.values
        .where((n) => folderId == null || n.folderId == folderId)
        .where((n) =>
            q.isEmpty ||
            normalizeForSearch(n.title).contains(q) ||
            normalizeForSearch(n.content).contains(q))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  @override
  Future<Note?> getNote(int id) async => notes[id];

  @override
  Future<Note> saveNote(Note note) async {
    saveCount++;
    final saved = note.id == null ? note.copyWith(id: _nextId++) : note;
    notes[saved.id!] = saved;
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteNote(int id) async {
    notes.remove(id);
    notifyListeners();
  }

  @override
  Future<void> restoreNote(Note note) async {
    notes[note.id!] = note;
    notifyListeners();
  }
}

/// Testlerde veritabanı yerine kullanılan, bellekte çalışan klasör deposu.
class FakeFolderRepository extends FolderRepository {
  FakeFolderRepository({this.notes});

  /// Verilirse klasör silinince içindeki notlar klasörsüz bırakılır
  /// (gerçek veritabanındaki ON DELETE SET NULL gibi).
  final FakeNoteRepository? notes;

  final Map<int, Folder> folders = {};
  int _nextId = 1;

  @override
  Future<List<Folder>> getFolders() async =>
      folders.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<Folder> createFolder(String name) async {
    final folder = Folder(id: _nextId++, name: name, createdAt: DateTime(2026));
    folders[folder.id!] = folder;
    notifyListeners();
    return folder;
  }

  @override
  Future<void> renameFolder(int id, String name) async {
    folders[id] = folders[id]!.copyWith(name: name);
    notifyListeners();
  }

  @override
  Future<void> deleteFolder(int id) async {
    folders.remove(id);
    final noteRepo = notes;
    if (noteRepo != null) {
      for (final note in noteRepo.notes.values.toList()) {
        if (note.folderId == id) {
          noteRepo.notes[note.id!] = note.copyWith(folderId: () => null);
        }
      }
    }
    notifyListeners();
  }
}

Note testNote({
  int? id,
  String title = 'Başlık',
  String content = 'İçerik',
  int? folderId,
  DateTime? updatedAt,
}) {
  final date = updatedAt ?? DateTime(2026, 11, 26, 10);
  return Note(
    id: id,
    title: title,
    content: content,
    folderId: folderId,
    createdAt: date,
    updatedAt: date,
  );
}
