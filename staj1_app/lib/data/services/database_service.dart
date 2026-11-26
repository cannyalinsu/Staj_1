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
  static const _version = 1;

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
        version: _version,
        // Klasör silinince notların folder_id'si NULL olsun diye
        // foreign key desteğini açıyoruz (SQLite'ta varsayılan kapalı).
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _onCreate,
        // İleride tablo yapısı değişince version artırılıp
        // onUpgrade ile göç (migration) yazılacak.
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
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_notes_folder ON notes(folder_id)');
  }
}
