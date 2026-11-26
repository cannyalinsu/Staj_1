import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../domain/models/checklist_item.dart';
import '../../domain/models/drawing.dart';
import '../../domain/models/note.dart';
import '../../domain/models/note_pdf.dart';
import '../repositories/folder_repository.dart';
import '../repositories/note_repository.dart';
import 'image_storage_service.dart';

/// Yedekten geri yükleme sonucu.
class RestoreResult {
  const RestoreResult({required this.added, required this.skipped});

  /// Yeni eklenen not sayısı.
  final int added;

  /// Zaten var olduğu için atlanan not sayısı.
  final int skipped;
}

/// Geçerli bir yedek dosyası değil.
class InvalidBackupException implements Exception {
  const InvalidBackupException();

  @override
  String toString() => 'Geçerli bir Notlarım yedek dosyası değil.';
}

/// Tüm notları (fotoğraf ve PDF'lerle birlikte) tek bir zip dosyasına yazar
/// ve böyle bir dosyadan geri yükler.
///
/// Zip içeriği:
/// - `notlarim.json`: klasörler ve notlar
/// - `images/<ad>`: fotoğraflar
/// - `pdfs/<ad>`: PDF dosyaları
///
/// Geri yükleme mevcut notları **silmez**: yedekteki notlar eklenir, aynı
/// not (aynı oluşturulma zamanı ve başlık) zaten varsa atlanır. Böylece
/// aynı yedek iki kez yüklense de not çoğalmaz.
class BackupService {
  BackupService({
    required this._notes,
    required this._folders,
    required this._images,
    required this._pdfs,
  });

  static const formatVersion = 1;
  static const _jsonName = 'notlarim.json';

  final NoteRepository _notes;
  final FolderRepository _folders;
  final ImageStorageService _images;
  final PdfStorageService _pdfs;

  // ---- Dışa aktarma ----

  /// Yedeği [directory] içine yazar ve dosyayı döndürür.
  Future<File> export(Directory directory, {DateTime? now}) async {
    now ??= DateTime.now();
    final notes = await _notes.getNotes();
    final folders = await _folders.getFolders();

    final archive = Archive();
    final json = {
      'format': formatVersion,
      'exportedAt': now.millisecondsSinceEpoch,
      'folders': [
        for (final f in folders)
          {
            'id': f.id,
            'name': f.name,
            'createdAt': f.createdAt.millisecondsSinceEpoch,
          },
      ],
      'notes': [for (final n in notes) _noteToJson(n)],
    };
    final jsonBytes = utf8.encode(jsonEncode(json));
    archive.addFile(ArchiveFile(_jsonName, jsonBytes.length, jsonBytes));

    Future<void> addFiles(
      Iterable<String> names,
      String folder,
      File Function(String) fileOf,
    ) async {
      for (final name in names.toSet()) {
        final file = fileOf(name);
        if (!await file.exists()) continue; // eksik dosya yedeği bozmasın
        final bytes = await file.readAsBytes();
        archive.addFile(ArchiveFile('$folder/$name', bytes.length, bytes));
      }
    }

    await addFiles(notes.expand((n) => n.images), 'images', _images.file);
    await addFiles([for (final n in notes) ?n.pdf?.file], 'pdfs', _pdfs.file);

    final stamp =
        '${now.year}-${_two(now.month)}-${_two(now.day)}_${_two(now.hour)}${_two(now.minute)}';
    final out = File(p.join(directory.path, 'notlarim-yedek-$stamp.zip'));
    await out.writeAsBytes(ZipEncoder().encode(archive));
    return out;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static Map<String, Object?> _noteToJson(Note n) => {
    'title': n.title,
    'content': n.content,
    'folderId': n.folderId,
    'drawing': n.drawing?.toJson(),
    'checklist': n.checklist.isEmpty
        ? null
        : ChecklistItem.listToJson(n.checklist),
    'images': n.images,
    'tags': n.tags,
    'pdf': n.pdf?.toJson(),
    'isPinned': n.isPinned,
    'createdAt': n.createdAt.millisecondsSinceEpoch,
    'updatedAt': n.updatedAt.millisecondsSinceEpoch,
  };

  // ---- Geri yükleme ----

  /// [bytes] bir yedek zip dosyasının içeriği. Bozuksa
  /// [InvalidBackupException] fırlatır.
  Future<RestoreResult> restore(List<int> bytes) async {
    final Archive archive;
    final Map<String, dynamic> json;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
      final entry = archive.findFile(_jsonName);
      if (entry == null) throw const InvalidBackupException();
      json = jsonDecode(utf8.decode(entry.content)) as Map<String, dynamic>;
    } on InvalidBackupException {
      rethrow;
    } catch (_) {
      throw const InvalidBackupException();
    }
    if (json['format'] is! int || (json['format'] as int) > formatVersion) {
      throw const InvalidBackupException();
    }

    // Klasörler: aynı adlı klasör varsa onu kullan, yoksa oluştur.
    final existingFolders = {
      for (final f in await _folders.getFolders()) f.name.toLowerCase(): f.id!,
    };
    final folderIdMap = <int, int>{};
    for (final raw in (json['folders'] as List? ?? const [])) {
      final f = raw as Map<String, dynamic>;
      final name = f['name'] as String;
      final id =
          existingFolders[name.toLowerCase()] ??
          (await _folders.createFolder(name)).id!;
      existingFolders[name.toLowerCase()] = id;
      folderIdMap[f['id'] as int] = id;
    }

    // Aynı not iki kez eklenmesin.
    String key(DateTime created, String title) =>
        '${created.millisecondsSinceEpoch}|$title';
    final known = {
      for (final n in await _notes.getNotes()) key(n.createdAt, n.title),
    };

    var added = 0;
    var skipped = 0;
    for (final raw in (json['notes'] as List? ?? const [])) {
      final n = raw as Map<String, dynamic>;
      final created = DateTime.fromMillisecondsSinceEpoch(
        n['createdAt'] as int,
      );
      final title = n['title'] as String;
      if (!known.add(key(created, title))) {
        skipped++;
        continue;
      }
      // Dosya adları yedekten geldiği için yol kısmı atılır (../ ile başka
      // klasördeki dosyalara erişilmesin).
      final images = [
        for (final name in (n['images'] as List? ?? const []).cast<String>())
          p.basename(name),
      ];
      final pdf = switch (n['pdf']) {
        final String s => _safePdf(NotePdf.fromJson(s)),
        _ => null,
      };
      await _restoreFiles(archive, 'images', images, _images);
      if (pdf != null) await _restoreFiles(archive, 'pdfs', [pdf.file], _pdfs);

      await _notes.saveNote(
        Note(
          title: title,
          content: n['content'] as String,
          folderId: switch (n['folderId']) {
            final int id => folderIdMap[id],
            _ => null,
          },
          drawing: switch (n['drawing']) {
            final String s => Drawing.fromJson(s),
            _ => null,
          },
          checklist: switch (n['checklist']) {
            final String s => ChecklistItem.listFromJson(s),
            _ => const [],
          },
          images: images,
          tags: (n['tags'] as List? ?? const []).cast<String>(),
          pdf: pdf,
          isPinned: n['isPinned'] as bool? ?? false,
          createdAt: created,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(n['updatedAt'] as int),
        ),
      );
      added++;
    }
    return RestoreResult(added: added, skipped: skipped);
  }

  static NotePdf _safePdf(NotePdf pdf) => NotePdf(
    file: p.basename(pdf.file),
    title: pdf.title,
    annotations: pdf.annotations,
  );

  Future<void> _restoreFiles(
    Archive archive,
    String folder,
    List<String> names,
    FileStorageService storage,
  ) async {
    for (final raw in names) {
      // Zip içinden gelen adı güvene alma: sadece dosya adı kısmı kullanılır.
      final name = p.basename(raw);
      final entry = archive.findFile('$folder/$name');
      if (entry == null) continue;
      final target = storage.file(name);
      if (await target.exists()) continue;
      await target.writeAsBytes(entry.content);
    }
  }
}
