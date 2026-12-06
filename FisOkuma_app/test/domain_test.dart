import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/checks.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/money.dart';
import 'package:mizan/domain/posting.dart';
import 'package:mizan/domain/qr_parser.dart';
import 'package:mizan/domain/receipt_parser.dart';
import 'package:mizan/domain/tax_ids.dart';

const company = Company(id: 1, name: 'Yılmaz Gıda', taxId: '1234567890', bookType: BookType.balance, hasCar: true);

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
      expect(r.sellerName, 'KARDEŞLER MARKET');
      expect(r.sellerTaxId, '1234567890');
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
      expect(r.sellerTaxId, '4829157360');
      expect(r.uncertain, contains('taxId'));
    });
  });

  group('kontrol ve kayıt', () {
    Doc doc({double total = 2400, Category cat = Category.fuel, String? number = '1'}) => Doc(
      id: 1,
      companyId: 1,
      sellerTaxId: '1234567890',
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
      final issues = checkDoc(d, company: company, others: [doc().copyWith(id: 2)], now: DateTime(2026, 12, 5));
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
}
