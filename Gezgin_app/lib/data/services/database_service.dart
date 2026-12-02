import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Uygulamanın yerel veritabanı. Şema değişince [version]'ı artır ve
/// [_onUpgrade]'e adım ekle.
class DatabaseService {
  static const version = 3;

  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'gezgin.db');
    return openDatabase(
      path,
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE trips (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER,
        distance_m REAL NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE points (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
        lat REAL NOT NULL,
        lng REAL NOT NULL,
        alt REAL,
        accuracy REAL,
        time INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_points_trip ON points(trip_id, time)');
    await _createPhotos(db);
    await _v3(db);
  }

  /// v3: saha notları ve gezi adım sayısı.
  Future<void> _v3(Database db) async {
    await db.execute('ALTER TABLE trips ADD COLUMN steps INTEGER');
    await db.execute('''
      CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trip_id INTEGER REFERENCES trips(id) ON DELETE CASCADE,
        text TEXT NOT NULL,
        lat REAL NOT NULL,
        lng REAL NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_notes_trip ON notes(trip_id)');
  }

  Future<void> _createPhotos(Database db) async {
    await db.execute('''
      CREATE TABLE photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trip_id INTEGER REFERENCES trips(id) ON DELETE CASCADE,
        path TEXT NOT NULL,
        lat REAL NOT NULL,
        lng REAL NOT NULL,
        taken_at INTEGER NOT NULL,
        labels TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('CREATE INDEX idx_photos_trip ON photos(trip_id)');
  }

  Future<void> _onUpgrade(Database db, int from, int to) async {
    if (from < 2) await _createPhotos(db); // v2: fotoğraflar
    if (from < 3) await _v3(db);
  }
}
