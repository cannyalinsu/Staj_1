import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/models/asset.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:mizan/domain/models/move.dart';

/// Yeni sürümün eklediği alan, eski sürüm kaydı okuyup yeniden yazınca silinmemeli.
void main() {
  final d = DateTime(2026, 12, 3);
  const extra = {'yeniAlan': 'v2', 'sayi': 7};

  test('firma: davetle katılımdan sonra bilgi düzenlenince usedInvite silinmez', () {
    final m = {...const Company(name: 'A', taxId: '1234567890').toMap(), 'usedInvite': 'ABCDEF', ...extra};
    final c = Company.fromMap('c1', m).copyWith(name: 'B');
    expect(c.toMap(), containsPair('usedInvite', 'ABCDEF'));
    expect(c.toMap(), containsPair('yeniAlan', 'v2'));
    expect(c.toMap()['name'], 'B');
  });

  test('belge', () {
    final doc = Doc(
      companyId: 'c1', partyTaxId: '1234567890', date: d, total: 120, payment: Payment.card, createdAt: d,
      lines: const [VatLine(rate: 20, base: 100, vat: 20)],
    );
    final back = Doc.fromMap('1', {...doc.toMap(), ...extra}).copyWith(note: () => 'x');
    expect(back.toMap(), containsPair('yeniAlan', 'v2'));
    expect(back.toMap(), containsPair('sayi', 7));
    expect(back.toMap()['note'], 'x');
  });

  test('demirbaş', () {
    final a = Asset(companyId: 'c1', name: 'Bilgisayar', cost: 30000, date: d, life: 4);
    expect(Asset.fromMap('1', {...a.toMap(), ...extra}).copyWith(id: '2').toMap(), containsPair('yeniAlan', 'v2'));
  });

  test('personel', () {
    final e = Employee(companyId: 'c1', name: 'Ayşe', gross: 40000, start: d);
    expect(Employee.fromMap('1', {...e.toMap(), ...extra}).copyWith(id: '2').toMap(), containsPair('yeniAlan', 'v2'));
  });

  test('cari hareket', () {
    final mv = Move(companyId: 'c1', kind: MoveKind.collection, partyName: 'X', date: d, amount: 100);
    final back = Move.fromMap('1', {...mv.toMap(), ...extra}).copyWith(status: PaperStatus.settled);
    expect(back.toMap(), containsPair('yeniAlan', 'v2'));
  });

  test('belge: fatura kalemleri ve adres silinince kayıtta geri gelmez', () {
    final doc = Doc(
      companyId: 'c1', partyTaxId: '1234567890', date: d, total: 120, payment: Payment.card, createdAt: d,
      lines: const [VatLine(rate: 20, base: 100, vat: 20)], direction: Direction.sale,
      items: const [InvoiceItem(name: 'Danışmanlık', price: 100)], partyAddress: 'Kadıköy', partyTaxOffice: 'Kadıköy',
    );
    final saved = Doc.fromMap('1', doc.toMap());
    expect(saved.extra, isEmpty, reason: 'dolu belgede hiçbir alan bilinmeyen sayılmamalı');
    final cleared = Doc.fromMap('1', saved.copyWith(items: const [], partyAddress: '', partyTaxOffice: '').toMap());
    expect(cleared.items, isEmpty);
    expect(cleared.partyAddress, '');
    expect(cleared.partyTaxOffice, '');
    expect(cleared.extra, isEmpty, reason: 'bilinen alan bilinmeyen sayılmamalı');
  });

  test('bilinen alan, eski kopyasının üstüne yazılır', () {
    final c = Company.fromMap('c1', {...const Company(name: 'A', taxId: '1').toMap()});
    expect(c.copyWith(name: 'Z').toMap()['name'], 'Z');
  });
}
