import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/data/services/ledger_store.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/models/asset.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:mizan/domain/models/move.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _d = DateTime(2026, 12, 3);

/// İki firmaya da her türden kayıt yazar.
Future<void> fill(LedgerStore s) async {
  for (final c in ['c1', 'c2']) {
    await s.saveCompany(Company(id: c, name: 'Firma $c', taxId: '1234567890', advisorUid: 'u1'));
    await s.saveDoc(Doc(
      id: 'doc-$c', companyId: c, partyTaxId: '1234567890', date: _d, total: 120, payment: Payment.card, createdAt: _d,
      lines: const [VatLine(rate: 20, base: 100, vat: 20)], hasImage: true,
    ));
    await s.saveAsset(Asset(id: 'a-$c', companyId: c, name: 'Masa', cost: 5000, date: _d, life: 5));
    final e = Employee(id: 'e-$c', companyId: c, name: 'Ayşe', tckn: '10000000146', gross: 40000, start: _d);
    await s.saveRecord('employees', e.id!, e.toMap());
    final m = Move(id: 'm-$c', companyId: c, kind: MoveKind.collection, partyName: 'X', date: _d, amount: 100);
    await s.saveRecord('moves', m.id!, m.toMap());
  }
}

Future<List<String>> left(LedgerStore s) async => [
  for (final c in await s.companies()) 'firma ${c.id}',
  for (final d in await s.docs()) 'belge ${d.companyId}',
  for (final a in await s.assets()) 'demirbaş ${a.companyId}',
  for (final k in recordKinds)
    for (final (_, m) in await s.records(k)) '$k ${m['companyId']}',
];

void main() {
  test('telefondaki depo: firma silinince yalnız onun kayıtları gider', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final s = await SqliteStore.open(path: inMemoryDatabasePath);
    await fill(s);
    await s.deleteCompany('c1');
    expect(await left(s), unorderedEquals(['firma c2', 'belge c2', 'demirbaş c2', 'employees c2', 'moves c2']));
    await s.close();
  });
}
