import '../../domain/models/drawing.dart';
import '../../domain/models/note.dart';
import '../../utils/search_text.dart';
import '../services/database_service.dart';
import 'note_repository.dart';

/// [NoteRepository]'nin cihazdaki SQLite veritabanını kullanan hali.
class NoteRepositoryLocal extends NoteRepository {
  NoteRepositoryLocal({required this._database});

  final DatabaseService _database;

  @override
  Future<List<Note>> getNotes({int? folderId, String query = ''}) async {
    final rows = await _database.db.query(
      'notes',
      where: folderId != null ? 'folder_id = ?' : null,
      whereArgs: folderId != null ? [folderId] : null,
      orderBy: 'updated_at DESC, id DESC',
    );
    final notes = rows.map(_fromRow);

    // Arama SQL'de değil Dart'ta yapılıyor: SQLite'ın LIKE'ı
    // Türkçe harflerde (İ/ı, Ş/ş...) büyük-küçük harf ayırt edebiliyor.
    final q = normalizeForSearch(query.trim());
    if (q.isEmpty) return notes.toList();
    return notes
        .where((n) =>
            normalizeForSearch(n.title).contains(q) ||
            normalizeForSearch(n.content).contains(q))
        .toList();
  }

  @override
  Future<Note?> getNote(int id) async {
    final rows = await _database.db.query(
      'notes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<Note> saveNote(Note note) async {
    final Note saved;
    if (note.id == null) {
      final id = await _database.db.insert('notes', _toRow(note));
      saved = note.copyWith(id: id);
    } else {
      await _database.db.update(
        'notes',
        _toRow(note),
        where: 'id = ?',
        whereArgs: [note.id],
      );
      saved = note;
    }
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteNote(int id) async {
    await _database.db.delete('notes', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  @override
  Future<void> restoreNote(Note note) async {
    await _database.db.insert('notes', {'id': note.id, ..._toRow(note)});
    notifyListeners();
  }

  Map<String, Object?> _toRow(Note note) => {
        'title': note.title,
        'content': note.content,
        'folder_id': note.folderId,
        'drawing': note.drawing?.toJson(),
        'created_at': note.createdAt.millisecondsSinceEpoch,
        'updated_at': note.updatedAt.millisecondsSinceEpoch,
      };

  Note _fromRow(Map<String, Object?> row) => Note(
        id: row['id'] as int,
        title: row['title'] as String,
        content: row['content'] as String,
        folderId: row['folder_id'] as int?,
        drawing: switch (row['drawing']) {
          final String json => Drawing.fromJson(json),
          _ => null,
        },
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
      );
}
