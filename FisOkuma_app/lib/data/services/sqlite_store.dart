import 'dart:convert';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import 'ledger_store.dart';

/// Bu telefondaki depo (deneme ve çevrimdışı kullanım). Kayıtlar JSON olarak tutulur.
class SqliteStore implements LedgerStore {
  SqliteStore._(this._db);

  static const version = 3;
  final Database _db;

  /// [path] verilmezse uygulamanın veritabanı; testte bellekte açılır.
  static Future<SqliteStore> open({String? path}) async {
    Future<void> records(Database db) =>
        db.execute('CREATE TABLE IF NOT EXISTS records(kind TEXT NOT NULL, id TEXT NOT NULL, company_id TEXT NOT NULL, data TEXT NOT NULL, PRIMARY KEY(kind, id))');
    Future<void> create(Database db) async {
      await db.execute('CREATE TABLE companies(id TEXT PRIMARY KEY, data TEXT NOT NULL)');
      await db.execute('CREATE TABLE docs(id TEXT PRIMARY KEY, company_id TEXT NOT NULL, data TEXT NOT NULL)');
      await db.execute('CREATE INDEX docs_company ON docs(company_id)');
      await db.execute('CREATE TABLE assets(id TEXT PRIMARY KEY, company_id TEXT NOT NULL, data TEXT NOT NULL)');
      await db.execute('CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      await records(db);
    }

    final db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), 'mizan.db'),
      version: version,
      onCreate: (db, _) => create(db),
      onUpgrade: (db, from, _) async {
        // 1 → 2: tamsayı kimlikten metin kimliğe. Eski sürümde yalnız deneme verisi vardı.
        if (from < 2) {
          await db.execute('DROP TABLE IF EXISTS docs');
          await db.execute('DROP TABLE IF EXISTS companies');
          await db.delete('settings');
          await create(db);
        }
        // 2 → 3: personel ve cari hareketler.
        if (from == 2) await records(db);
      },
    );
    return SqliteStore._(db);
  }

  @override
  Stream<void> get changes => const Stream.empty();

  Map<String, Object?> _json(Object? v) => (jsonDecode(v as String) as Map).cast<String, Object?>();

  Future<void> _put(String table, String id, Map<String, Object?> data, {String? companyId}) => _db.insert(
    table,
    {'id': id, 'company_id': ?companyId, 'data': jsonEncode(data)},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  @override
  Future<List<Company>> companies() async => [
    for (final r in await _db.query('companies')) Company.fromMap(r['id'] as String, _json(r['data'])),
  ]..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<void> saveCompany(Company c) => _put('companies', c.id!, c.toMap());

  @override
  Future<void> deleteCompany(String id) => _db.transaction((t) async {
    for (final table in ['docs', 'assets', 'records']) {
      await t.delete(table, where: 'company_id = ?', whereArgs: [id]);
    }
    await t.delete('companies', where: 'id = ?', whereArgs: [id]);
  });

  @override
  Future<List<Doc>> docs() async => [for (final r in await _db.query('docs')) Doc.fromMap(r['id'] as String, _json(r['data']))];

  @override
  Future<String> saveDoc(Doc d) async {
    await _put('docs', d.id!, d.toMap(), companyId: d.companyId);
    return d.id!;
  }

  @override
  Future<void> deleteDoc(Doc d) => _db.delete('docs', where: 'id = ?', whereArgs: [d.id]);

  @override
  Future<List<Asset>> assets() async => [for (final r in await _db.query('assets')) Asset.fromMap(r['id'] as String, _json(r['data']))];

  @override
  Future<void> saveAsset(Asset a) => _put('assets', a.id!, a.toMap(), companyId: a.companyId);

  @override
  Future<void> deleteAsset(Asset a) => _db.delete('assets', where: 'id = ?', whereArgs: [a.id]);

  @override
  Future<List<(String, Map<String, Object?>)>> records(String kind) async => [
    for (final r in await _db.query('records', where: 'kind = ?', whereArgs: [kind])) (r['id'] as String, _json(r['data'])),
  ];

  @override
  Future<void> saveRecord(String kind, String id, Map<String, Object?> data) => _db.insert(
    'records',
    {'kind': kind, 'id': id, 'company_id': data['companyId'], 'data': jsonEncode(data)},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  @override
  Future<void> deleteRecord(String kind, String companyId, String id) =>
      _db.delete('records', where: 'kind = ? AND id = ?', whereArgs: [kind, id]);

  @override
  Future<Map<String, String>> settings() async => {
    for (final r in await _db.query('settings')) r['key'] as String: r['value'] as String,
  };

  @override
  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      await _db.delete('settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await _db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<Uint8List?> image(Doc d) async => null;

  /// Veriyi siler; çalışma kipi (yerel/bulut) ayarı korunur.
  @override
  Future<void> clear() async {
    await _db.delete('docs');
    await _db.delete('assets');
    await _db.delete('records');
    await _db.delete('companies');
    await _db.delete('settings', where: 'key != ?', whereArgs: ['mode']);
  }

  @override
  Future<void> close() async {}
}
