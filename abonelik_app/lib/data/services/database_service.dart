import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Yerel SQLite veritabanını açar ve tabloları oluşturur.
///
/// Testlerde [factory] olarak `sqflite_common_ffi`'nin bellek içi
/// veritabanı verilir; uygulamada varsayılan sqflite kullanılır.
class DatabaseService {
  DatabaseService({DatabaseFactory? factory, this._path})
    : _factory = factory ?? databaseFactory;

  static const _fileName = 'subtrack.db';

  /// Tablo yapısı her değiştiğinde 1 artırılır ve [_onUpgrade]'a
  /// eski sürümden geçiş adımı eklenir.
  ///
  /// Sürüm 1: subscriptions
  /// Sürüm 2: subscriptions.cancelled_at (iptal edilenler, tasarruf)
  /// Sürüm 3: deneme, sözleşme bitişi, bildirim süresi, uzama, iptal bağlantısı
  /// Sürüm 4: usage_checks (aylık değer kontrolü)
  /// Sürüm 5: subscriptions.is_variable, installments; amount_history
  static const version = 5;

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
      CREATE TABLE subscriptions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        amount_minor INTEGER NOT NULL,
        currency TEXT NOT NULL,
        cycle_unit TEXT NOT NULL,
        cycle_count INTEGER NOT NULL,
        start_date TEXT NOT NULL,
        category TEXT NOT NULL,
        color INTEGER NOT NULL,
        remind_days INTEGER,
        note TEXT NOT NULL DEFAULT '',
        cancelled_at TEXT,
        is_trial INTEGER NOT NULL DEFAULT 0,
        commitment_end TEXT,
        notice_days INTEGER NOT NULL DEFAULT 0,
        renew_months INTEGER,
        cancel_url TEXT NOT NULL DEFAULT '',
        is_variable INTEGER NOT NULL DEFAULT 0,
        installments INTEGER
      )
    ''');
    await _createUsageChecks(db);
    await _createAmountHistory(db);
  }

  /// Tutar geçmişi: fiyat değişiklikleri ve değişken fatura tutarları.
  Future<void> _createAmountHistory(Database db) => db.execute('''
    CREATE TABLE amount_history (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscription_id INTEGER NOT NULL,
      amount_minor INTEGER NOT NULL,
      date TEXT NOT NULL
    )
  ''');

  /// Her abonelik için ayda bir kayıt (aynı ay tekrar yazılırsa değişir).
  Future<void> _createUsageChecks(Database db) => db.execute('''
    CREATE TABLE usage_checks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscription_id INTEGER NOT NULL,
      month TEXT NOT NULL,
      bucket TEXT NOT NULL,
      decision TEXT NOT NULL,
      UNIQUE (subscription_id, month)
    )
  ''');

  Future<void> _onUpgrade(Database db, int from, int to) async {
    if (from < 2) {
      await db.execute(
        'ALTER TABLE subscriptions ADD COLUMN cancelled_at TEXT',
      );
    }
    if (from < 3) {
      for (final column in const [
        'is_trial INTEGER NOT NULL DEFAULT 0',
        'commitment_end TEXT',
        'notice_days INTEGER NOT NULL DEFAULT 0',
        'renew_months INTEGER',
        "cancel_url TEXT NOT NULL DEFAULT ''",
      ]) {
        await db.execute('ALTER TABLE subscriptions ADD COLUMN $column');
      }
    }
    if (from < 4) await _createUsageChecks(db);
    if (from < 5) {
      await db.execute(
        'ALTER TABLE subscriptions ADD COLUMN '
        'is_variable INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE subscriptions ADD COLUMN installments INTEGER',
      );
      await _createAmountHistory(db);
      // Mevcut aboneliklerin bugünkü tutarı, ilk ödemeden beri geçerli sayılır.
      await db.execute(
        'INSERT INTO amount_history (subscription_id, amount_minor, date) '
        'SELECT id, amount_minor, start_date FROM subscriptions',
      );
    }
  }
}
