import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Yerel SQLite veritabanını açar ve tabloları oluşturur.
///
/// Testlerde [factory] olarak `sqflite_common_ffi`'nin bellek içi
/// veritabanı verilir; uygulamada varsayılan sqflite kullanılır.
class DatabaseService {
  DatabaseService({DatabaseFactory? factory, this._path})
    : _factory = factory ?? databaseFactory;

  static const _fileName = 'notes.db';

  /// Tablo yapısı her değiştiğinde 1 artırılır ve [_onUpgrade]'a
  /// eski sürümden geçiş adımı eklenir.
  ///
  /// Sürüm 1: notes, folders
  /// Sürüm 2: notes.drawing (el yazısı)
  /// Sürüm 3: notes.is_pinned, notes.checklist, notes.images; tags, note_tags
  /// Sürüm 4: notes.pdf (PDF eki ve sayfa üstü notlar)
  /// Sürüm 5: notes.deleted_at (çöp kutusu)
  /// Sürüm 6: notes.reminder_at (hatırlatıcı)
  static const version = 6;

  final DatabaseFactory _factory;
  final String? _path;
  Database? _db;

  Database get db {
    final db = _db;
    if (db == null) {
      throw StateError('DatabaseService.open() çağrılmadan önce kullanıldı.');
    }
    return db;
  }

  Future<void> open() async {
    final path = _path ?? p.join(await _factory.getDatabasesPath(), _fileName);
    _db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        // Klasör silinince notların folder_id'si NULL olsun diye
        // foreign key desteğini açıyoruz (SQLite'ta varsayılan kapalı).
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE folders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        folder_id INTEGER REFERENCES folders(id) ON DELETE SET NULL,
        drawing TEXT,
        is_pinned INTEGER NOT NULL DEFAULT 0,
        checklist TEXT,
        images TEXT,
        pdf TEXT,
        deleted_at INTEGER,
        reminder_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_notes_folder ON notes(folder_id)');
    await _createTagTables(db);
  }

  /// Etiketler: bir not birden çok etikete, bir etiket birden çok nota
  /// sahip olabilir (çoka-çok ilişki). note_tags bu bağlantıyı tutar.
  Future<void> _createTagTables(Database db) async {
    await db.execute('''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE
      )
    ''');
    await db.execute('''
      CREATE TABLE note_tags (
        note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (note_id, tag_id)
      )
    ''');
    await db.execute('CREATE INDEX idx_note_tags_tag ON note_tags(tag_id)');
  }

  /// Uygulamayı eski bir sürümden güncelleyen kullanıcıların veritabanını
  /// notlarını kaybetmeden yeni yapıya taşır. Adımlar sırayla çalışır.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE notes ADD COLUMN drawing TEXT');
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE notes ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute('ALTER TABLE notes ADD COLUMN checklist TEXT');
      await db.execute('ALTER TABLE notes ADD COLUMN images TEXT');
      await _createTagTables(db);
    }
    if (oldVersion < 4) {
      await db.execute('ALTER TABLE notes ADD COLUMN pdf TEXT');
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE notes ADD COLUMN deleted_at INTEGER');
    }
    if (oldVersion < 6) {
      await db.execute('ALTER TABLE notes ADD COLUMN reminder_at INTEGER');
    }
  }
}
