import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import 'ledger_store.dart';

class SqliteStore implements LedgerStore {
  SqliteStore._(this._db);

  static const version = 1;
  final Database _db;

  static Future<SqliteStore> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'mizan.db'),
      version: version,
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE companies(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, tax_id TEXT NOT NULL,
          book_type TEXT NOT NULL, has_car INTEGER NOT NULL)''');
        await db.execute('''CREATE TABLE docs(
          id INTEGER PRIMARY KEY AUTOINCREMENT, company_id INTEGER NOT NULL, type TEXT NOT NULL,
          status TEXT NOT NULL, source TEXT NOT NULL, seller_name TEXT, seller_tax_id TEXT,
          buyer_tax_id TEXT, number TEXT, z_no TEXT, ettn TEXT, date INTEGER, lines TEXT NOT NULL,
          total REAL, payment TEXT NOT NULL, category TEXT NOT NULL, image_path TEXT, note TEXT,
          uncertain TEXT NOT NULL, created_at INTEGER NOT NULL)''');
        await db.execute('CREATE INDEX docs_company ON docs(company_id)');
        await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      },
    );
    return SqliteStore._(db);
  }

  @override
  Future<List<Company>> companies() async => [
    for (final r in await _db.query('companies', orderBy: 'name'))
      Company(
        id: r['id'] as int,
        name: r['name'] as String,
        taxId: r['tax_id'] as String,
        bookType: BookType.values.byName(r['book_type'] as String),
        hasCar: r['has_car'] == 1,
      ),
  ];

  @override
  Future<int> saveCompany(Company c) async {
    final row = {'name': c.name, 'tax_id': c.taxId, 'book_type': c.bookType.name, 'has_car': c.hasCar ? 1 : 0};
    if (c.id == null) return _db.insert('companies', row);
    await _db.update('companies', row, where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  @override
  Future<List<Doc>> docs() async => [for (final r in await _db.query('docs')) _doc(r)];

  @override
  Future<int> saveDoc(Doc d) async {
    final row = {
      'company_id': d.companyId,
      'type': d.type.name,
      'status': d.status.name,
      'source': d.source.name,
      'seller_name': d.sellerName,
      'seller_tax_id': d.sellerTaxId,
      'buyer_tax_id': d.buyerTaxId,
      'number': d.number,
      'z_no': d.zNo,
      'ettn': d.ettn,
      'date': d.date?.millisecondsSinceEpoch,
      'lines': jsonEncode([for (final l in d.lines) l.toJson()]),
      'total': d.total,
      'payment': d.payment.name,
      'category': d.category.name,
      'image_path': d.imagePath,
      'note': d.note,
      'uncertain': d.uncertain.join(','),
      'created_at': d.createdAt.millisecondsSinceEpoch,
    };
    if (d.id == null) return _db.insert('docs', row);
    await _db.update('docs', row, where: 'id = ?', whereArgs: [d.id]);
    return d.id!;
  }

  Doc _doc(Map<String, Object?> r) {
    DateTime? ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
    final unc = r['uncertain'] as String;
    return Doc(
      id: r['id'] as int,
      companyId: r['company_id'] as int,
      type: DocType.values.byName(r['type'] as String),
      status: DocStatus.values.byName(r['status'] as String),
      source: DocSource.values.byName(r['source'] as String),
      sellerName: r['seller_name'] as String?,
      sellerTaxId: r['seller_tax_id'] as String?,
      buyerTaxId: r['buyer_tax_id'] as String?,
      number: r['number'] as String?,
      zNo: r['z_no'] as String?,
      ettn: r['ettn'] as String?,
      date: ms(r['date']),
      lines: [for (final m in jsonDecode(r['lines'] as String) as List) VatLine.fromJson(m as Map<String, dynamic>)],
      total: (r['total'] as num?)?.toDouble(),
      payment: Payment.values.byName(r['payment'] as String),
      category: Category.values.byName(r['category'] as String),
      imagePath: r['image_path'] as String?,
      note: r['note'] as String?,
      uncertain: unc.isEmpty ? const {} : unc.split(',').toSet(),
      createdAt: ms(r['created_at'])!,
    );
  }

  @override
  Future<void> deleteDoc(int id) => _db.delete('docs', where: 'id = ?', whereArgs: [id]);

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
  Future<void> clear() async {
    await _db.delete('docs');
    await _db.delete('companies');
    await _db.delete('settings');
  }
}
