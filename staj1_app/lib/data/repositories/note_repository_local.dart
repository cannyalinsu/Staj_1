import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/checklist_item.dart';
import '../../domain/models/drawing.dart';
import '../../domain/models/note.dart';
import '../../domain/models/note_pdf.dart';
import '../../utils/search_text.dart';
import '../services/database_service.dart';
import '../services/reminder_service.dart';
import 'note_repository.dart';

/// [NoteRepository]'nin cihazdaki SQLite veritabanını kullanan hali.
class NoteRepositoryLocal extends NoteRepository {
  NoteRepositoryLocal({required this._database, this._reminders});

  final DatabaseService _database;

  /// Verilirse not değişince bildirimler de güncellenir (zamanla, iptal).
  final ReminderService? _reminders;

  Database get _db => _database.db;

  @override
  Future<List<Note>> getNotes({
    int? folderId,
    String? tag,
    String query = '',
  }) async {
    // Çöpteki notlar listede görünmez.
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (folderId != null) {
      where.add('folder_id = ?');
      args.add(folderId);
    }
    if (tag != null) {
      where.add(
        'id IN (SELECT nt.note_id FROM note_tags nt '
        'JOIN tags t ON t.id = nt.tag_id WHERE t.name = ? COLLATE NOCASE)',
      );
      args.add(tag);
    }
    final rows = await _db.query(
      'notes',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'is_pinned DESC, updated_at DESC, id DESC',
    );
    final tagsByNote = await _loadTags();
    final notes = rows.map((r) => _fromRow(r, tagsByNote[r['id']] ?? const []));

    // Arama SQL'de değil Dart'ta yapılıyor: SQLite'ın LIKE'ı
    // Türkçe harflerde (İ/ı, Ş/ş...) büyük-küçük harf ayırt edebiliyor.
    final q = normalizeForSearch(query.trim());
    if (q.isEmpty) return notes.toList();
    return notes.where((n) => _matches(n, q)).toList();
  }

  bool _matches(Note note, String q) {
    bool has(String text) => normalizeForSearch(text).contains(q);
    return has(note.title) ||
        has(note.content) ||
        note.checklist.any((i) => has(i.text)) ||
        (note.pdf != null && has(note.pdf!.title)) ||
        note.tags.any(has);
  }

  @override
  Future<Note?> getNote(int id) async {
    final rows = await _db.query(
      'notes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final tags = await _loadTags(noteId: id);
    return _fromRow(rows.first, tags[id] ?? const []);
  }

  @override
  Future<Note> saveNote(Note note) async {
    final saved = await _db.transaction((txn) async {
      if (note.id == null) {
        final id = await txn.insert('notes', _toRow(note));
        await _syncTags(txn, id, note.tags);
        return note.copyWith(id: id);
      }
      await txn.update(
        'notes',
        _toRow(note),
        where: 'id = ?',
        whereArgs: [note.id],
      );
      await _syncTags(txn, note.id!, note.tags);
      return note;
    });
    await _reminders?.sync(saved);
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteNote(int id) async {
    // Not silinmez, çöp kutusuna atılır (30 gün sonra kalıcı silinir).
    await _db.update(
      'notes',
      {'deleted_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _reminders?.cancel(id);
    notifyListeners();
  }

  @override
  Future<void> restoreNote(Note note) async {
    await _db.transaction((txn) async {
      final restored = await txn.update(
        'notes',
        {'deleted_at': null},
        where: 'id = ?',
        whereArgs: [note.id],
      );
      if (restored == 0) {
        // Kalıcı silinmişse baştan ekle.
        await txn.insert('notes', {'id': note.id, ..._toRow(note)});
        await _syncTags(txn, note.id!, note.tags);
      }
    });
    // Çöpten dönen notun hatırlatıcısı (hâlâ gelecekteyse) yeniden zamanlanır.
    final restored = await getNote(note.id!);
    if (restored != null) await _reminders?.sync(restored);
    notifyListeners();
  }

  @override
  Future<List<Note>> getTrashedNotes() async {
    final rows = await _db.query(
      'notes',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    final tagsByNote = await _loadTags();
    return [for (final r in rows) _fromRow(r, tagsByNote[r['id']] ?? const [])];
  }

  @override
  Future<void> deleteNotePermanently(int id) async {
    await _db.transaction((txn) async {
      await txn.delete('notes', where: 'id = ?', whereArgs: [id]);
      await _deleteUnusedTags(txn);
    });
    notifyListeners();
  }

  @override
  Future<void> emptyTrash() async {
    await _db.transaction((txn) async {
      await txn.delete('notes', where: 'deleted_at IS NOT NULL');
      await _deleteUnusedTags(txn);
    });
    notifyListeners();
  }

  @override
  Future<int> purgeExpiredTrash({
    Duration maxAge = const Duration(days: 30),
  }) async {
    final cutoff = DateTime.now().subtract(maxAge).millisecondsSinceEpoch;
    final count = await _db.transaction((txn) async {
      final n = await txn.delete(
        'notes',
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
      await _deleteUnusedTags(txn);
      return n;
    });
    if (count > 0) notifyListeners();
    return count;
  }

  // ---- Etiketler ----

  @override
  Future<List<String>> getTags() async {
    final rows = await _db.rawQuery(
      'SELECT name FROM tags WHERE id IN (SELECT nt.tag_id FROM note_tags nt '
      'JOIN notes n ON n.id = nt.note_id WHERE n.deleted_at IS NULL) '
      'ORDER BY name COLLATE NOCASE',
    );
    return [for (final r in rows) r['name'] as String];
  }

  @override
  Future<void> renameTag(String from, String to) async {
    final newName = normalizeTag(to);
    if (newName == null) return;
    await _db.transaction((txn) async {
      final fromId = await _tagId(txn, from);
      if (fromId == null) return;
      final existingId = await _tagId(txn, newName);
      if (existingId != null && existingId != fromId) {
        // Aynı adlı etiket zaten var: notları ona taşı, eskisini sil.
        await txn.rawInsert(
          'INSERT OR IGNORE INTO note_tags (note_id, tag_id) '
          'SELECT note_id, ? FROM note_tags WHERE tag_id = ?',
          [existingId, fromId],
        );
        await txn.delete('tags', where: 'id = ?', whereArgs: [fromId]);
      } else {
        await txn.update(
          'tags',
          {'name': newName},
          where: 'id = ?',
          whereArgs: [fromId],
        );
      }
    });
    notifyListeners();
  }

  @override
  Future<void> deleteTag(String name) async {
    await _db.delete(
      'tags',
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [name],
    );
    notifyListeners();
  }

  Future<int?> _tagId(DatabaseExecutor db, String name) async {
    final rows = await db.query(
      'tags',
      columns: ['id'],
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [name],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  /// Notun etiket bağlantılarını [tags] listesine eşitler.
  Future<void> _syncTags(
    DatabaseExecutor db,
    int noteId,
    List<String> tags,
  ) async {
    await db.delete('note_tags', where: 'note_id = ?', whereArgs: [noteId]);
    for (final raw in tags) {
      final name = normalizeTag(raw);
      if (name == null) continue;
      await db.rawInsert('INSERT OR IGNORE INTO tags (name) VALUES (?)', [
        name,
      ]);
      final tagId = await _tagId(db, name);
      await db.rawInsert(
        'INSERT OR IGNORE INTO note_tags (note_id, tag_id) VALUES (?, ?)',
        [noteId, tagId],
      );
    }
    await _deleteUnusedTags(db);
  }

  Future<void> _deleteUnusedTags(DatabaseExecutor db) =>
      db.delete('tags', where: 'id NOT IN (SELECT tag_id FROM note_tags)');

  /// Not id'si → etiket adları. [noteId] verilirse sadece o not.
  Future<Map<int, List<String>>> _loadTags({int? noteId}) async {
    final rows = await _db.rawQuery(
      'SELECT nt.note_id, t.name FROM note_tags nt JOIN tags t ON t.id = nt.tag_id'
      '${noteId != null ? ' WHERE nt.note_id = ?' : ''} '
      'ORDER BY t.name COLLATE NOCASE',
      [?noteId],
    );
    final result = <int, List<String>>{};
    for (final r in rows) {
      result
          .putIfAbsent(r['note_id'] as int, () => [])
          .add(r['name'] as String);
    }
    return result;
  }

  // ---- Fotoğraflar ----

  @override
  Future<Set<String>> getAllImageNames() async {
    final rows = await _db.query(
      'notes',
      columns: ['images'],
      where: 'images IS NOT NULL',
    );
    return {for (final r in rows) ..._decodeImages(r['images'] as String?)};
  }

  @override
  Future<Set<String>> getAllPdfNames() async {
    final rows = await _db.query(
      'notes',
      columns: ['pdf'],
      where: 'pdf IS NOT NULL',
    );
    return {for (final r in rows) NotePdf.fromJson(r['pdf'] as String).file};
  }

  static List<String> _decodeImages(String? json) =>
      json == null ? const [] : (jsonDecode(json) as List).cast<String>();

  // ---- Satır <-> model dönüşümü ----

  Map<String, Object?> _toRow(Note note) => {
    'title': note.title,
    'content': note.content,
    'folder_id': note.folderId,
    'drawing': note.drawing?.toJson(),
    'is_pinned': note.isPinned ? 1 : 0,
    // deleted_at burada yazılmaz: silme/geri alma ayrı işlemlerle yapılır.
    'reminder_at': note.reminderAt?.millisecondsSinceEpoch,
    'checklist': note.checklist.isEmpty
        ? null
        : ChecklistItem.listToJson(note.checklist),
    'images': note.images.isEmpty ? null : jsonEncode(note.images),
    'pdf': note.pdf?.toJson(),
    'created_at': note.createdAt.millisecondsSinceEpoch,
    'updated_at': note.updatedAt.millisecondsSinceEpoch,
  };

  Note _fromRow(Map<String, Object?> row, List<String> tags) => Note(
    id: row['id'] as int,
    title: row['title'] as String,
    content: row['content'] as String,
    folderId: row['folder_id'] as int?,
    drawing: switch (row['drawing']) {
      final String json => Drawing.fromJson(json),
      _ => null,
    },
    checklist: switch (row['checklist']) {
      final String json => ChecklistItem.listFromJson(json),
      _ => const [],
    },
    images: _decodeImages(row['images'] as String?),
    pdf: switch (row['pdf']) {
      final String json => NotePdf.fromJson(json),
      _ => null,
    },
    tags: tags,
    isPinned: row['is_pinned'] == 1,
    deletedAt: switch (row['deleted_at']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
    reminderAt: switch (row['reminder_at']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
  );
}
