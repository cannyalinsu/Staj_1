import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/calendar.dart';
import 'package:mizan/domain/cari.dart';
import 'package:mizan/domain/checks.dart';
import 'package:mizan/domain/models/asset.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:mizan/domain/models/move.dart';
import 'package:mizan/domain/money.dart';
import 'package:mizan/domain/payroll.dart';
import 'package:mizan/domain/posting.dart';
import 'package:mizan/domain/qr_parser.dart';
import 'package:mizan/domain/receipt_parser.dart';
import 'package:mizan/domain/reports.dart';
import 'package:mizan/domain/returns.dart';
import 'package:mizan/domain/tax_ids.dart';
import 'package:mizan/domain/ubl.dart';

const company = Company(id: 'c1', name: 'Yılmaz Gıda', taxId: '1234567890', bookType: BookType.balance, hasCar: true);

void main() {
  group('tutar', () {
    test('biçimler', () {
      expect(parseAmount('*1.234,56'), 1234.56);
      expect(parseAmount('₺186,50'), 186.5);
      expect(parseAmount('1234.56'), 1234.56);
      expect(parseAmount('1.075'), 1075);
      expect(parseAmount('1O,00'), 10);
      expect(tl(1234.5), '₺1.234,50');
      expect(tl(0.07, symbol: false), '0,07');
    });
  });

  group('vergi no', () {
    test('VKN ve TCKN', () {
      expect(isValidVkn('1234567890'), isTrue);
      expect(isValidVkn('1234567891'), isFalse);
      expect(isValidTckn('10000000146'), isTrue);
      expect(isValidTckn('10000000147'), isFalse);
    });
  });

  group('karekod', () {
    test('e-arşiv, iki oran, boşluklu anahtar', () {
      final r = parseQr('{"vkntckn":"1234567890","avkntckn":"11111111111","senaryo":"EARSIVFATURA","tip":"SATIS",'
          '"tarih":"2026-12-02","no":"GIB2026000000001","ettn":"abc","parabirimi":"TRY","malhizmettoplam":"1050.00",'
          '"kdvmatrah(20)":"1000.00","hesaplanankdv(20)":"200.00","kdvmatrah (10)":"50.00","hesaplanankdv (10)":"5.00",'
          '"vergidahil":"1255.00","odenecek":"1255.00"}')!;
      expect(r.type, DocType.eArchive);
      expect(r.lines.map((l) => l.rate), [10, 20]);
      expect(r.total, 1255);
      expect(r.date, DateTime(2026, 12, 2));
      expect(r.uncertain, {'seller'});
    });

    test('karekod olmayan metin', () => expect(parseQr('https://example.com'), isNull));
  });

  group('fiş', () {
    const text = '''KARDEŞLER MARKET
ATATÜRK CAD. NO:5
KADIKÖY V.D. 1234567890
TARİH: 03.12.2026 SAAT: 14:22
FİŞ NO: 0042
EKMEK %1 *101,00
DETERJAN %20 *120,00
KALEM %10 *55,00
TOPKDV *25,00
TOPLAM *276,00
KREDİ KARTI *276,00
Z NO: 0123''';

    test('alanlar ve oranlar', () {
      final r = parseReceipt(text);
      expect(r.partyName, 'KARDEŞLER MARKET');
      expect(r.partyTaxId, '1234567890');
      expect(r.date, DateTime(2026, 12, 3));
      expect(r.number, '0042');
      expect(r.zNo, '0123');
      expect(r.total, 276);
      expect(r.lines.map((l) => l.rate), [1, 10, 20]);
      expect(r.payment, Payment.card);
      expect(r.category, Category.market);
      expect(r.uncertain.contains('total'), isFalse);
    });

    test('kalemsiz fişte tek oran tahmini', () {
      final r = parseReceipt('YILDIZ PETROL\nTARIH 03.12.2026\nTOPKDV *400,00\nTOPLAM *2.400,00\nNAKIT');
      expect(r.lines.single.rate, 20);
      expect(r.lines.single.base, 2000);
      expect(r.category, Category.fuel);
      expect(r.payment, Payment.cash);
    });

    test('kontrol hanesi tutmayan VKN yine de gösterilir', () {
      final r = parseReceipt('A MARKET\nKADIKOY V.D. 4829157360\nTOPLAM *10,00');
      expect(r.partyTaxId, '4829157360');
      expect(r.uncertain, contains('taxId'));
    });
  });

  group('kontrol ve kayıt', () {
    Doc doc({double total = 2400, Category cat = Category.fuel, String? number = '1'}) => Doc(
      id: '1',
      companyId: 'c1',
      partyTaxId: '1234567890',
      number: number,
      date: DateTime(2026, 12, 3),
      lines: const [VatLine(rate: 20, base: 2000, vat: 400)],
      total: total,
      payment: Payment.card,
      category: cat,
      createdAt: DateTime(2026, 12, 3),
    );

    test('toplam tutmuyor ve mükerrer', () {
      final d = doc(total: 2500);
      final issues = checkDoc(d, company: company, others: [doc().copyWith(id: '2')], now: DateTime(2026, 12, 5));
      final texts = issues.map((i) => i.text);
      expect(texts, contains('Toplam tutmuyor'));
      expect(texts, contains('Mükerrer olabilir'));
      expect(issues.first.level, Level.error);
    });

    test('fatura sınırı', () {
      final d = doc(total: 14400).copyWith(lines: const [VatLine(rate: 20, base: 12000, vat: 2400)]);
      expect(checkDoc(d, company: company, now: DateTime(2026, 12, 5)).map((i) => i.text), contains('₺12.000 üstü fatura olmalı'));
    });

    test('binek akaryakıt kaydı %70/%30', () {
      final e = suggestEntries(doc(), company);
      expect([for (final x in e) '${x.account} ${x.debit} ${x.credit}'], ['770 1400.0 0.0', '689 600.0 0.0', '191 400.0 0.0', '309 0.0 2400.0']);
    });

    test('serbest meslek stopajı', () {
      final d = doc(cat: Category.service).copyWith(
        type: DocType.freelance,
        lines: const [VatLine(rate: 20, base: 10000, vat: 2000)],
        payment: Payment.bank,
      );
      final e = suggestEntries(d, company);
      final debit = e.fold(0.0, (a, x) => a + x.debit), credit = e.fold(0.0, (a, x) => a + x.credit);
      expect(debit, credit);
      expect(e.firstWhere((x) => x.account == '360').credit, 2000);
      expect(e.firstWhere((x) => x.account == '102').credit, 10000);
    });
  });

  group('satış ve raporlar', () {
    Doc sale({double base = 1000, int month = 11, Payment pay = Payment.credit, DocStatus st = DocStatus.approved}) => Doc(
      id: 's$month$base',
      companyId: 'c1',
      direction: Direction.sale,
      status: st,
      partyTaxId: '1234567890',
      date: DateTime(2026, month, 10),
      lines: [VatLine(rate: 20, base: base, vat: base * 0.2)],
      total: base * 1.2,
      payment: pay,
      createdAt: DateTime(2026, month, 10),
    );
    Doc buy({double base = 2500, int month = 11, DocStatus st = DocStatus.approved}) => Doc(
      id: 'b$month$base$st',
      companyId: 'c1',
      status: st,
      partyTaxId: '1234567890',
      date: DateTime(2026, month, 5),
      lines: [VatLine(rate: 20, base: base, vat: base * 0.2)],
      total: base * 1.2,
      category: Category.goods,
      createdAt: DateTime(2026, month, 5),
    );

    test('veresiye satış kaydı', () {
      final e = suggestEntries(sale(), company);
      expect([for (final x in e) '${x.account} ${x.debit} ${x.credit}'], ['120 1200.0 0.0', '600 0.0 1000.0', '391 0.0 200.0']);
    });

    test('serbest meslek satışında stopaj', () {
      final e = suggestEntries(sale(base: 10000).copyWith(type: DocType.freelance, payment: Payment.bank), company);
      expect(e.firstWhere((x) => x.account == '193').debit, 2000);
      expect(e.first.debit, 10000);
    });

    test('KDV devreden aya taşınır', () {
      final m = vatMonths([sale(), buy(), sale(base: 2000, month: 12)], DateTime(2026, 12));
      expect(m.first.carryOut, 300);
      expect(m.last.carryIn, 300);
      expect(m.last.payable, 100);
    });

    test('mizan borç ve alacak eşit', () {
      final lines = journal(
        docs: [sale(), buy()],
        assets: const [],
        company: company,
        config: const PostingConfig(),
        from: DateTime(2026),
        to: DateTime(2026, 12, 31),
      );
      final rows = trialBalance(lines);
      final d = rows.fold(0.0, (a, r) => a + r.debit);
      final c = rows.fold(0.0, (a, r) => a + r.credit);
      expect(r2(d), r2(c));
      expect(rows.firstWhere((r) => r.account == '600').balance, -1000);
    });

    test('Ba sınırı ve taslak hariç', () {
      final rows = babs([buy(base: 3000), buy(base: 3000.5), buy(base: 9000, st: DocStatus.draft)], 2026, 11);
      expect(rows.length, 1);
      expect(rows.first.count, 2);
      expect(rows.first.sale, isFalse);
    });

    test('amortisman planı', () {
      final a = Asset(companyId: 'c1', name: 'Makine', cost: 10000, date: DateTime(2026, 3), life: 5, method: DepMethod.declining);
      expect([for (final s in a.schedule()) s.$2], [4000, 2400, 1440, 864, 1296]);
      expect(a.accumulated(2027), 6400);
    });

    test('takvim hafta sonunu pazartesiye kaydırır', () {
      final list = deadlines(DateTime(2026, 12, 6), BookType.balance, days: 40);
      expect(list.firstWhere((d) => d.title.startsWith('KDV')).date, DateTime(2026, 12, 28));
      expect(list.firstWhere((d) => d.title.startsWith('Muhtasar')).date, DateTime(2026, 12, 28));
    });
  });

  group('bordro', () {
    Employee emp(double gross) => Employee(id: 'e', companyId: 'c1', name: 'Ali Kaya', gross: gross, start: DateTime(2025, 6, 1));

    test('asgari ücretli net 28.075,50 ve vergi yok', () {
      for (final m in [1, 7, 12]) {
        final s = payslip(emp(33030), 2026, m)!;
        expect(s.net, 28075.5);
        expect(s.incomeTax, 0);
        expect(s.stamp, 0);
      }
    });

    test('50.000 brütte istisna düşülür', () {
      final s = payslip(emp(50000), 2026, 1)!;
      expect(s.employeeSgk, 7000);
      expect(s.incomeTax, closeTo(2163.68, 0.02));
      expect(s.stamp, closeTo(128.80, 0.01));
      expect(s.net, closeTo(40207.52, 0.03));
    });

    test('ay ortası giriş gün orantılı', () {
      final e = Employee(companyId: 'c1', name: 'Ece', gross: 33030, start: DateTime(2026, 12, 16));
      expect(payslip(e, 2026, 12)!.days, 16);
      expect(payslip(e, 2026, 11), isNull);
    });

    test('bordro kaydı denk', () {
      final e = payrollEntries(payroll([emp(33030), emp(61234.56)], 2026, 12));
      final d = e.fold(0.0, (a, x) => a + x.debit);
      final c = e.fold(0.0, (a, x) => a + x.credit);
      expect(r2(d), r2(c));
    });
  });

  group('cari ve fatura', () {
    final sale = Doc(
      id: 's1',
      companyId: 'c1',
      direction: Direction.sale,
      type: DocType.eArchive,
      status: DocStatus.sent,
      partyName: 'Ayşe Demir',
      partyTaxId: '10000000146',
      partyAddress: 'Moda Cd. 5, Kadıköy/İstanbul',
      number: 'MZN2026000000001',
      ettn: 'abc',
      date: DateTime(2026, 12, 1),
      items: const [InvoiceItem(name: 'Pasta & börek', qty: 2, price: 500, rate: 10)],
      lines: linesOf(const [InvoiceItem(name: 'Pasta & börek', qty: 2, price: 500, rate: 10)]),
      total: 1100,
      payment: Payment.credit,
      createdAt: DateTime(2026, 12, 1),
    );
    final cheque = Move(
      id: 'm1',
      companyId: 'c1',
      kind: MoveKind.collection,
      method: MoveMethod.cheque,
      partyName: 'Ayşe Demir',
      partyTaxId: '10000000146',
      date: DateTime(2026, 12, 3),
      amount: 1000,
      due: DateTime(2027, 1, 15),
    );

    test('vadeli satış ve çekle tahsilat bakiyesi', () {
      final a = cariAccounts([sale], [cheque], company);
      expect(a.single.balance, 100);
      expect(cariAccounts([sale], [cheque.copyWith(status: PaperStatus.bounced)], company).single.balance, 1100);
    });

    test('tahsil edilen çek iki kayıt', () {
      final e = moveEntries(cheque.copyWith(status: PaperStatus.settled, settledAt: () => DateTime(2027, 1, 15)));
      expect(e.length, 2);
      expect([for (final x in e.last.$2) x.account], ['102', '101']);
    });

    test('UBL-TR alanları', () {
      final x = ublInvoice(sale, company);
      expect(x, contains('<cbc:ProfileID>EARSIVFATURA</cbc:ProfileID>'));
      expect(x, contains('schemeID="TCKN">10000000146'));
      expect(x, contains('<cbc:FamilyName>Demir</cbc:FamilyName>'));
      expect(x, contains('<cbc:CityName>İstanbul</cbc:CityName>'));
      expect(x, contains('Pasta &amp; börek'));
      expect(x, contains('<cbc:PayableAmount currencyID="TRY">1100.00</cbc:PayableAmount>'));
    });

    test('KDV-1 taslağı', () {
      final r = kdvReturn([sale.copyWith(status: DocStatus.approved)], 2026, 12);
      expect(r.payable, 100);
      expect(r.due, DateTime(2026, 12 + 1, 28));
    });
  });
}
