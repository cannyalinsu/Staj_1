import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Yerel veritabanı. Şema değişince [version]'ı artır ve [_onUpgrade]'e
/// adım ekle.
class DatabaseService {
  static const version = 1;

  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'cekim.db');
    return openDatabase(
      path,
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        width REAL NOT NULL,
        height REAL NOT NULL,
        router_x REAL,
        router_y REAL,
        updated_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE rooms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        plan_id INTEGER NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        x REAL NOT NULL, y REAL NOT NULL, w REAL NOT NULL, h REAL NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE samples (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        plan_id INTEGER NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
        x REAL NOT NULL, y REAL NOT NULL,
        rssi REAL NOT NULL,
        link_speed INTEGER,
        frequency INTEGER,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_rooms_plan ON rooms(plan_id)');
    await db.execute('CREATE INDEX idx_samples_plan ON samples(plan_id)');
  }
}
