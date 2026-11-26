import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:staj1_app/data/repositories/folder_repository.dart';
import 'package:staj1_app/data/repositories/note_repository.dart';
import 'package:staj1_app/data/services/image_picker_service.dart';
import 'package:staj1_app/data/services/image_storage_service.dart';
import 'package:staj1_app/data/services/pdf_picker_service.dart';
import 'package:staj1_app/data/services/pdf_renderer_service.dart';
import 'package:staj1_app/domain/models/folder.dart';
import 'package:staj1_app/domain/models/note.dart';
import 'package:staj1_app/utils/search_text.dart';

/// Testlerde veritabanı yerine kullanılan, bellekte çalışan not deposu.
class FakeNoteRepository extends NoteRepository {
  final Map<int, Note> notes = {};
  int _nextId = 1;
  int saveCount = 0;

  @override
  Future<List<Note>> getNotes({
    int? folderId,
    String? tag,
    String query = '',
  }) async {
    final q = normalizeForSearch(query.trim());
    bool has(String t) => normalizeForSearch(t).contains(q);
    final result =
        notes.values
            .where((n) => folderId == null || n.folderId == folderId)
            .where(
              (n) =>
                  tag == null ||
                  n.tags.any((t) => t.toLowerCase() == tag.toLowerCase()),
            )
            .where(
              (n) =>
                  q.isEmpty ||
                  has(n.title) ||
                  has(n.content) ||
                  n.checklist.any((i) => has(i.text)) ||
                  n.tags.any(has),
            )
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

  /// Çöp kutusundaki notlar (gerçek depodaki deleted_at karşılığı).
  final Map<int, Note> trashed = {};

  @override
  Future<void> deleteNote(int id) async {
    final removed = notes.remove(id);
    if (removed != null) {
      trashed[id] = removed.copyWith(deletedAt: () => DateTime.now());
    }
    notifyListeners();
  }

  @override
  Future<void> restoreNote(Note note) async {
    trashed.remove(note.id);
    notes[note.id!] = note.copyWith(deletedAt: () => null);
    notifyListeners();
  }

  @override
  Future<List<Note>> getTrashedNotes() async =>
      trashed.values.toList()
        ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));

  @override
  Future<void> deleteNotePermanently(int id) async {
    trashed.remove(id);
    notifyListeners();
  }

  @override
  Future<void> emptyTrash() async {
    trashed.clear();
    notifyListeners();
  }

  @override
  Future<int> purgeExpiredTrash({
    Duration maxAge = const Duration(days: 30),
  }) async {
    final cutoff = DateTime.now().subtract(maxAge);
    final old = trashed.keys
        .where((id) => trashed[id]!.deletedAt!.isBefore(cutoff))
        .toList();
    old.forEach(trashed.remove);
    return old.length;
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
  Future<Set<String>> getAllImageNames() async => {
    for (final n in notes.values) ...n.images,
  };

  @override
  Future<Set<String>> getAllPdfNames() async => {
    for (final n in notes.values) ?n.pdf?.file,
  };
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

/// Dosya sistemine dokunmayan dosya deposu: kaydedilen dosyalara sıralı ad verir.
mixin _FakeFileStorage implements FileStorageService {
  final saved = <String>[];
  int _next = 1;

  @override
  Future<void> init() async {}

  @override
  File file(String name) => File('/fake/$name');

  String _nextName() {
    final name = 'file${_next++}$defaultExtension';
    saved.add(name);
    return name;
  }

  @override
  Future<String> save(String sourcePath) async => _nextName();

  @override
  Future<String> saveWith(
    String extension,
    Future<void> Function(File) write,
  ) async => _nextName();

  @override
  Future<int> deleteUnused(Set<String> usedNames) async => 0;
}

class FakeImageStorage with _FakeFileStorage implements ImageStorageService {
  @override
  String get folderName => 'images';

  @override
  String get defaultExtension => '.jpg';
}

class FakePdfStorage with _FakeFileStorage implements PdfStorageService {
  @override
  String get folderName => 'pdfs';

  @override
  String get defaultExtension => '.pdf';
}

/// Dosya seçici yerine: [nextName] verilirse o adda bir PDF "seçilir".
class FakePdfPicker implements PdfPickerService {
  String? nextName = 'Ders notları.pdf';

  @override
  Future<PickedPdf?> pick() async {
    final name = nextName;
    if (name == null) return null;
    return PickedPdf(name: name, writeTo: (_) async {});
  }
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

/// Gerçek PDF motoru yerine: her sayfayı 1x1 beyaz PNG olarak "çizer".
class FakePdfRenderer implements PdfRendererService {
  FakePdfRenderer({this.pageCount = 3, this.fail = false});

  final int pageCount;
  final bool fail;
  final openedPaths = <String>[];

  @override
  Future<OpenedPdf> open(String path) async {
    openedPaths.add(path);
    if (fail) throw Exception('bozuk PDF');
    return _FakeOpenedPdf(pageCount);
  }
}

class _FakeOpenedPdf implements OpenedPdf {
  _FakeOpenedPdf(this.pageCount);

  @override
  final int pageCount;

  @override
  Size pageSize(int page) => const Size(600, 800);

  @override
  Future<Uint8List> renderPage(int page, int widthPx) async => whitePixelPng;

  @override
  Future<void> close() async {}
}

/// Geçerli, 1x1 piksellik beyaz bir PNG.
final whitePixelPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xFF,
  0xFF,
  0xFF,
  0x7F,
  0x00,
  0x09,
  0xFB,
  0x03,
  0xFD,
  0x05,
  0x43,
  0x45,
  0xCA,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);
