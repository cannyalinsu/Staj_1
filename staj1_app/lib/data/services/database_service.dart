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
  static const version = 2;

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
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_notes_folder ON notes(folder_id)');
  }

  /// Uygulamayı eski bir sürümden güncelleyen kullanıcıların veritabanını
  /// notlarını kaybetmeden yeni yapıya taşır. Adımlar sırayla çalışır.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE notes ADD COLUMN drawing TEXT');
    }
  }
}
