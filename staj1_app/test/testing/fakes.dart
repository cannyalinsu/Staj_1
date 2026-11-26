import 'dart:io';

import 'package:staj1_app/data/repositories/folder_repository.dart';
import 'package:staj1_app/data/repositories/note_repository.dart';
import 'package:staj1_app/data/services/image_picker_service.dart';
import 'package:staj1_app/data/services/image_storage_service.dart';
import 'package:staj1_app/domain/models/folder.dart';
import 'package:staj1_app/domain/models/note.dart';
import 'package:staj1_app/utils/search_text.dart';

/// Testlerde veritabanı yerine kullanılan, bellekte çalışan not deposu.
class FakeNoteRepository extends NoteRepository {
  final Map<int, Note> notes = {};
  int _nextId = 1;
  int saveCount = 0;

  @override
  Future<List<Note>> getNotes({int? folderId, String? tag, String query = ''}) async {
    final q = normalizeForSearch(query.trim());
    bool has(String t) => normalizeForSearch(t).contains(q);
    final result = notes.values
        .where((n) => folderId == null || n.folderId == folderId)
        .where((n) => tag == null || n.tags.any((t) => t.toLowerCase() == tag.toLowerCase()))
        .where((n) =>
            q.isEmpty ||
            has(n.title) ||
            has(n.content) ||
            n.checklist.any((i) => has(i.text)) ||
            n.tags.any(has))
        .toList()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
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

  @override
  Future<List<String>> getTags() async {
    final all = {for (final n in notes.values) ...n.tags}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return all;
  }

  @override
  Future<void> renameTag(String from, String to) async {
    for (final n in notes.values.toList()) {
      if (n.tags.contains(from)) {
        notes[n.id!] = n.copyWith(
          tags: {...n.tags.where((t) => t != from), to}.toList()..sort(),
        );
      }
    }
    notifyListeners();
  }

  @override
  Future<void> deleteTag(String name) async {
    for (final n in notes.values.toList()) {
      notes[n.id!] = n.copyWith(tags: n.tags.where((t) => t != name).toList());
    }
    notifyListeners();
  }

  @override
  Future<Set<String>> getAllImageNames() async =>
      {for (final n in notes.values) ...n.images};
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

/// Dosya sistemine dokunmayan fotoğraf deposu: kaydedilen yolları ad olarak tutar.
class FakeImageStorage implements ImageStorageService {
  final saved = <String>[];
  int _next = 1;

  @override
  Future<void> init() async {}

  @override
  File file(String name) => File('/fake/$name');

  @override
  Future<String> save(String sourcePath) async {
    final name = 'img${_next++}.jpg';
    saved.add(name);
    return name;
  }

  @override
  Future<int> deleteUnused(Set<String> usedNames) async => 0;
}

/// Kamera/galeri yerine önceden belirlenen sonucu döndürür.
class FakeImagePicker implements ImagePickerService {
  /// Sıradaki seçimde döndürülecek yol (`null` = kullanıcı vazgeçti).
  String? nextPath = '/tmp/photo.jpg';

  /// Verilirse seçim bu hatayla başarısız olur (ör. izin reddi).
  Object? error;
  final requests = <PhotoSource>[];

  @override
  Future<String?> pick(PhotoSource source) async {
    requests.add(source);
    if (error != null) throw error!;
    return nextPath;
  }
}
