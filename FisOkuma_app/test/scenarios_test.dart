// Sıkı senaryo testleri: farklı fiş/fatura metinleri, rastgele defter senaryoları (5 tohum),
// bordro, cari, UBL ve CSV değişmezleri, bozuk girdiye dayanıklılık.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/cari.dart';
import 'package:mizan/domain/export.dart';
import 'package:mizan/domain/models/asset.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:mizan/domain/models/move.dart';
import 'package:mizan/domain/money.dart';
import 'package:mizan/domain/ocr_rows.dart';
import 'package:mizan/domain/payroll.dart';
import 'package:mizan/domain/posting.dart';
import 'package:mizan/domain/qr_parser.dart';
import 'package:mizan/domain/receipt_parser.dart';
import 'package:mizan/domain/reports.dart';
import 'package:mizan/domain/tax_ids.dart';
import 'package:mizan/domain/ubl.dart';
import 'package:xml/xml.dart';

/// Son hanesi hesaplanmış geçerli VKN.
String vkn(String nine) => [for (var i = 0; i < 10; i++) '$nine$i'].firstWhere(isValidVkn);

const cents = 0.011;

void main() {
  final petrol = vkn('681045329');
  final lokanta = vkn('301228754');
  final eczane = vkn('550731906');
  final kirtasiye = vkn('412095387');
  final otopark = vkn('199402618');

  group('cihazda görülen OCR hataları', () {
    test('ondalıktan sonra boşluk ve N0 (sıfır) okunan fiş no', () {
      final r = parseReceipt('''ÖZTÜRK PETROL LTD.ŞTİ.
ESENYURT V.D. $petrol
TARİH:05/12/2026 SAAT:08:41
FİS N0:0187
MOTORİN %20 *2.169, 15
TOPKDV *361, 53
TOPLAM *2.169, 15
NAKİT *2.200,00
Z N0:0456''');
      expect(r.total, 2169.15);
      expect(r.number, '0187');
      expect(r.zNo, '0456');
      expect(r.lines.single.gross, 2169.15);
    });

    test('3° eğik fişte etiket ve tutar aynı satıra birleşir', () {
      // Sol sütun etiketler, sağ sütun tutarlar; 3° döndürülmüş, sağ uç ~27px aşağıda.
      const a = 3 * pi / 180;
      OcrLine at(String t, double x, double y, double w) =>
          OcrLine(t, x * cos(a) - y * sin(a), x * sin(a) + y * cos(a), 30, width: w, angle: a);
      final lines = <OcrLine>[];
      final rows = [('A4 KAĞIT %20', '*240,00'), ('KALEM %20', '*60,00'), ('TOPKDV', '*50,00'), ('TOPLAM', '*300,00')];
      for (var i = 0; i < rows.length; i++) {
        lines
          ..add(at(rows[i].$2, 640, 300.0 + i * 44, 130))
          ..add(at(rows[i].$1, 120, 300.0 + i * 44, 200));
      }
      expect(joinRows(lines).split('\n'), ['A4 KAĞIT %20 *240,00', 'KALEM %20 *60,00', 'TOPKDV *50,00', 'TOPLAM *300,00']);
      // Eğim düzeltmesi olmasa tutarlar etiketlerinden ayrılırdı.
      final flat = joinRows([for (final l in lines) OcrLine(l.text, l.cx, l.cy, l.height)]);
      expect(flat.split('\n').first, isNot('A4 KAĞIT %20 *240,00'));
    });
  });

  group('farklı fişler (OCR metni)', () {
    test('akaryakıt: litreli kalem, nakit, para üstü', () {
      final r = parseReceipt('''ÖZTÜRK PETROL ÜRÜNLERİ LTD.ŞTİ.
ESENYURT V.D. $petrol
TARİH:05/12/2026 SAAT:08:41
FİŞ NO:0187
MOTORİN 45,20 LT X 47,99
MOTORİN %20 *2.169,15
TOPKDV *361,53
TOPLAM *2.169,15
NAKİT *2.200,00
PARA ÜSTÜ *30,85
Z NO:0456''');
      expect(r.partyTaxId, petrol);
      expect(r.date, DateTime(2026, 12, 5));
      expect(r.number, '0187');
      expect(r.zNo, '0456');
      expect(r.total, 2169.15);
      expect(r.lines.single.rate, 20);
      expect(r.lines.single.vat, closeTo(361.53, cents));
      expect(r.payment, Payment.cash);
      expect(r.category, Category.fuel);
      expect(r.uncertain.intersection({'total', 'lines', 'date', 'taxId'}), isEmpty);
    });

    test('lokanta: iki kalem aynı oran, kredi kartı', () {
      final r = parseReceipt('''LEZZET SOFRASI LOKANTASI
KADIKÖY V.D.: $lokanta
03.12.2026 13:05
FİŞ NO 0021
ADANA KEBAP %10 *450,00
AYRAN %10 *60,00
TOPKDV *46,36
TOPLAM *510,00
KREDİ KARTI''');
      expect(r.lines.single.rate, 10);
      expect(r.lines.single.base, closeTo(463.64, cents));
      expect(r.total, 510);
      expect(r.payment, Payment.card);
      expect(r.category, Category.food);
      expect(r.uncertain.contains('total'), isFalse);
    });

    test('eczane: üç oran, OCR gürültüsü (O yerine 0, tireli tarih)', () {
      final r = parseReceipt('''DENİZ ECZANESİ
VKN $eczane
TARİH 01-12-2026
FİŞ NO: 0099
İLAÇ %10 *32O,00
VİTAMİN %20 *150,00
KOLONYA %20 *55,00
DİŞ MACUNU %20 *1.O0O,00
TOPKDV *234,09
TOPLAM *1.525,00
BANKA KARTI''');
      expect(r.date, DateTime(2026, 12, 1));
      expect(r.total, 1525);
      expect(r.lines.map((l) => l.rate), [10, 20]);
      expect(r.lines.fold(0.0, (a, l) => a + l.gross), closeTo(1525, cents));
      expect(r.uncertain.contains('total'), isFalse);
    });

    test('kırtasiye: "TOPLAM KDV" satırı genel toplamla karışmaz', () {
      final r = parseReceipt('''ÖZGÜR KIRTASİYE
$kirtasiye
02.12.2026
FİŞ NO:0310
A4 KAĞIT %20 *240,00
KALEM %20 *60,00
TOPLAM *300,00
TOPLAM KDV *50,00
KART''');
      expect(r.total, 300);
      expect(r.lines.single.vat, closeTo(50, cents));
      expect(r.category, Category.office);
      expect(r.uncertain.contains('total'), isFalse);
    });

    test('otopark: kalemsiz, oran TOPKDV\'den', () {
      final r = parseReceipt('''MERKEZ OTOPARK
VD $otopark
04.12.2026 18:20
TOPKDV *25,00
TOPLAM *150,00
NAKİT''');
      expect(r.lines.single.rate, 20);
      expect(r.lines.single.base, 125);
      expect(r.category, Category.transport);
      expect(r.uncertain.contains('lines'), isTrue, reason: 'tahmin edilen oran kullanıcıya gösterilmeli');
    });
  });

  group('farklı karekodlar', () {
    String qr(Map<String, String> m) => '{${m.entries.map((e) => '"${e.key}":"${e.value}"').join(',')}}';

    test('e-fatura üç oranlı, alıcı VKN', () {
      final r = parseQr(qr({
        'vkntckn': petrol,
        'avkntckn': lokanta,
        'senaryo': 'TEMELFATURA',
        'tip': 'SATIS',
        'tarih': '2026-11-30',
        'no': 'ABC2026000000123',
        'ettn': '7f1c2d3e-0000-4000-8000-000000000001',
        'parabirimi': 'TRY',
        'kdvmatrah(1)': '1000.00',
        'hesaplanankdv(1)': '10.00',
        'kdvmatrah(10)': '500.00',
        'hesaplanankdv(10)': '50.00',
        'kdvmatrah(20)': '2000.00',
        'hesaplanankdv(20)': '400.00',
        'vergidahil': '3960.00',
        'odenecek': '3960.00',
      }))!;
      expect(r.type, DocType.eInvoice);
      expect(r.lines.map((l) => l.rate).toSet(), {1, 10, 20});
      expect(r.total, 3960);
      expect(r.buyerTaxId, lokanta);
      expect(r.date, DateTime(2026, 11, 30));
    });

    test('e-arşiv bireysel alıcı (TCKN)', () {
      final r = parseQr(qr({
        'vkntckn': eczane,
        'avkntckn': '10000000146',
        'senaryo': 'EARSIVFATURA',
        'tip': 'SATIS',
        'tarih': '2026-12-02',
        'no': 'GIB2026000000777',
        'ettn': 'e',
        'parabirimi': 'TRY',
        'kdvmatrah(20)': '100.00',
        'hesaplanankdv(20)': '20.00',
        'vergidahil': '120.00',
        'odenecek': '120.00',
      }))!;
      expect(r.type, DocType.eArchive);
      expect(r.buyerTaxId, '10000000146');
      expect(r.total, 120);
    });

    test('bozuk ve kötü niyetli karekodlar çökertmez', () {
      final bad = [
        '{',
        '{"vkntckn":123}',
        '{"vkntckn":"1","kdvmatrah(20)":"abc","odenecek":"-5"}',
        '{"vkntckn":"${'9' * 5000}","tarih":"2026-13-45"}',
        '{"kdvmatrah(999)":"1e308","hesaplanankdv(999)":"1e308"}',
        '[1,2,3]',
        'null',
        '{"__proto__":{"x":1}}',
      ];
      for (final s in bad) {
        expect(() => parseQr(s), returnsNormally, reason: s.length > 60 ? s.substring(0, 60) : s);
      }
    });
  });

  test('rastgele metinle fiş okuma çökmez (2.000 deneme)', () {
    final rnd = Random(7);
    const alphabet = 'ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ0123456789 .,:*%/-\n';
    for (var i = 0; i < 2000; i++) {
      final s = String.fromCharCodes(List.generate(rnd.nextInt(400), (_) => alphabet.codeUnitAt(rnd.nextInt(alphabet.length))));
      expect(() => parseReceipt(s), returnsNormally);
      expect(() => parseQr(s), returnsNormally);
    }
  });

  // 5 ayrı tohumla rastgele firma yılı: her biri 5 işlem türünü (alış fişi, e-fatura alış,
  // serbest meslek, satış faturası, bordro + cari) karışık uygular ve defteri denetler.
  for (final seed in [11, 22, 33, 44, 55]) {
    group('senaryo tohum $seed', () {
      final w = _World(seed)..build();
      final company = w.company;

      test('her belgenin kaydı borç = alacak', () {
        for (final d in w.docs) {
          final e = suggestEntries(d, company);
          final dr = e.fold(0.0, (a, x) => a + x.debit);
          final cr = e.fold(0.0, (a, x) => a + x.credit);
          expect(r2(dr), closeTo(r2(cr), cents), reason: '${d.type} ${d.category} ${d.payment} ${d.direction}');
          expect(e.every((x) => x.debit >= 0 && x.credit >= 0), isTrue);
        }
      });

      final lines = journal(
        docs: w.docs,
        assets: w.assets,
        company: company,
        config: const PostingConfig(),
        from: DateTime(2026),
        to: DateTime(2026, 12, 31, 23, 59),
        employees: w.staff,
        moves: w.moves,
      );
      final rows = trialBalance(lines);
      double bal(String a) => rows.where((r) => r.account == a).fold(0.0, (x, r) => x + r.balance);

      test('mizan denk', () {
        final dr = rows.fold(0.0, (a, r) => a + r.debit);
        final cr = rows.fold(0.0, (a, r) => a + r.credit);
        expect(dr, closeTo(cr, cents * rows.length));
      });

      test('bilanço denk ve dönem sonucu gelir tablosuyla aynı', () {
        final b = balanceSheet(rows);
        expect(b.assets, closeTo(b.liabilities, 0.05));
        expect(b.result, closeTo(incomeStatement(rows).profit, 0.05));
      });

      test('KDV özeti mizanla aynı (191 ve 391) ve devreden zinciri tutarlı', () {
        final months = vatMonths(w.docs, DateTime(2026, 12));
        final deductible = months.fold(0.0, (a, m) => a + m.deductible);
        final calculated = months.fold(0.0, (a, m) => a + m.calculatedTotal);
        expect(bal('191'), closeTo(deductible, 0.05));
        expect(-bal('391'), closeTo(calculated, 0.05));
        for (var i = 0; i < months.length; i++) {
          final m = months[i];
          expect(m.calculatedTotal - m.deductible - m.carryIn, closeTo(m.payable - m.carryOut, cents));
          expect(m.payable >= 0 && m.carryOut >= 0, isTrue);
          if (i > 0) expect(m.carryIn, months[i - 1].carryOut);
        }
      });

      test('cari toplamı mizandaki 120 + 320 ile aynı', () {
        final cari = cariAccounts(w.docs, w.moves, company);
        final sum = cari.fold(0.0, (a, c) => a + c.balance);
        expect(sum, closeTo(bal('120') + bal('320'), 0.05));
      });

      test('bordro: brüt = net + kesintiler, tavan ve kümülatif vergi', () {
        final rules = PayrollRules.forYear(2026);
        for (final e in w.staff) {
          var cumTax = 0.0;
          Payslip? last;
          for (var m = 1; m <= 12; m++) {
            final s = payslip(e, 2026, m);
            if (s == null) continue;
            expect(s.gross, closeTo(s.net + s.employeeSgk + s.employeeUnemployment + s.incomeTax + s.stamp, cents));
            expect(s.sgkBase, lessThanOrEqualTo(rules.ceiling * s.days / 30 + cents));
            expect(s.incomeTax, greaterThanOrEqualTo(0));
            expect(s.stamp, greaterThanOrEqualTo(0));
            expect(s.net, greaterThan(0));
            cumTax += s.grossTax;
            last = s;
          }
          if (last != null) expect(cumTax, closeTo(rules.tax(last.cumulativeBase), 0.12));
        }
        final slips = [for (var m = 1; m <= 12; m++) ...payroll(w.staff, 2026, m)];
        expect(-bal('335'), closeTo(slips.fold(0.0, (a, s) => a + s.net), 0.05));
      });

      test('UBL-TR çıktısı geçerli XML ve tutarlar doğru', () {
        for (final d in w.docs.where((d) => d.issued)) {
          final x = XmlDocument.parse(ublInvoice(d, company));
          final payable = x.findAllElements('cbc:PayableAmount').single.innerText;
          expect(double.parse(payable), closeTo(d.baseTotal + d.vatTotal, cents));
          expect(x.findAllElements('cac:InvoiceLine').length, d.items.length);
          expect(x.findAllElements('cbc:Name').map((e) => e.innerText), containsAll(d.items.map((i) => i.name)));
        }
      });

      test('kayıtlar saklanıp geri okununca aynı', () {
        for (final d in w.docs) {
          expect(Doc.fromMap(d.id!, d.toMap()).toMap(), d.toMap());
        }
        for (final a in w.assets) {
          expect(Asset.fromMap(a.id!, a.toMap()).toMap(), a.toMap());
        }
        for (final e in w.staff) {
          expect(Employee.fromMap(e.id!, e.toMap()).toMap(), e.toMap());
        }
        for (final m in w.moves) {
          expect(Move.fromMap(m.id!, m.toMap()).toMap(), m.toMap());
        }
        expect(Company.fromMap('c', company.toMap()).toMap(), company.toMap());
      });

      test('CSV: her satır 10 sütun, formül etkisiz', () {
        final csv = journalCsv(w.docs.where((d) => d.status.booked).toList(), company, const PostingConfig());
        final rowsCsv = _parseCsv(csv.substring(1));
        expect(rowsCsv.every((r) => r.length == 10), isTrue);
        for (final r in rowsCsv.skip(1)) {
          for (final c in r) {
            expect(c.startsWith('='), isFalse, reason: c);
          }
        }
      });
    });
  }

  test('CSV hücresi: formül, ayraç, satır sonu', () {
    expect(csvCell('=HYPERLINK("http://x")'), '"\'=HYPERLINK(""http://x"")"');
    expect(csvCell('+90 555'), "'+90 555");
    expect(csvCell('a;b'), '"a;b"');
    expect(csvCell('a\nb'), '"a\nb"');
    expect(csvCell(12), '12');
  });

  test('kesilen faturada özel karakterler XML\'i bozmaz', () {
    final d = Doc(
      id: 'x',
      companyId: 'c',
      direction: Direction.sale,
      type: DocType.eInvoice,
      partyName: 'A&B <Ltd> "Şti" \'x\'',
      partyTaxId: petrol,
      number: 'MZN2026000000009',
      ettn: 'e',
      items: const [InvoiceItem(name: '<script>alert(1)</script> & çğış', price: 10)],
      lines: linesOf(const [InvoiceItem(name: 'x', price: 10)]),
      createdAt: DateTime(2026, 12, 1),
    );
    final x = XmlDocument.parse(ublInvoice(d, const Company(id: 'c', name: 'Ö&Ç', taxId: '1234567890')));
    expect(x.findAllElements('cbc:Name').map((e) => e.innerText), contains('<script>alert(1)</script> & çğış'));
  });
}

/// Basit CSV okuyucu (; ayraç, "" kaçışlı).
List<List<String>> _parseCsv(String s) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (quoted) {
      if (c == '"' && i + 1 < s.length && s[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (c == '"') {
        quoted = false;
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ';') {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n') {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  return rows;
}

/// Rastgele ama tekrarlanabilir bir firma yılı.
class _World {
  _World(int seed) : rnd = Random(seed);
  final Random rnd;
  final company = const Company(id: 'c', name: 'Deneme Gıda Ltd.', taxId: '4829157365', hasCar: true, address: 'X Cd. 1, Kadıköy/İstanbul', taxOffice: 'Kadıköy');
  final docs = <Doc>[];
  final assets = <Asset>[];
  final staff = <Employee>[];
  final moves = <Move>[];
  var _n = 0;

  T pick<T>(List<T> xs) => xs[rnd.nextInt(xs.length)];
  double money(double lo, double hi) => r2(lo + rnd.nextDouble() * (hi - lo));
  DateTime day() => DateTime(2026, 1 + rnd.nextInt(12), 1 + rnd.nextInt(28));
  String party() => vkn('${100000000 + rnd.nextInt(20) * 7919}');
  String id() => 'id${_n++}';
  DateTime _inYear(DateTime t) => t.year > 2026 ? DateTime(2026, 12, 31) : t;

  List<VatLine> randomLines() => [
    for (final rate in ({pick([1, 10, 20]), if (rnd.nextBool()) pick([0, 1, 10, 20])}).toList())
      VatLine(rate: rate, base: money(10, 20000), vat: 0),
  ].map((l) => VatLine(rate: l.rate, base: l.base, vat: r2(l.base * l.rate / 100))).toList();

  Doc doc({required Direction dir, required DocType type, required Category cat, List<VatLine>? lines, List<InvoiceItem> items = const []}) {
    final ls = lines ?? randomLines();
    final t = day();
    final party = this.party();
    return Doc(
      id: id(),
      companyId: company.id!,
      direction: dir,
      type: type,
      status: pick([DocStatus.approved, DocStatus.exported]),
      partyName: 'Taraf ${party.substring(0, 4)}',
      partyTaxId: party,
      number: '${1000 + _n}',
      date: t,
      lines: ls,
      total: r2(ls.fold(0.0, (a, l) => a + l.gross)),
      payment: pick(Payment.values),
      category: cat,
      items: items,
      ettn: items.isEmpty ? null : 'e$_n',
      createdAt: t,
    );
  }

  void build() {
    for (var i = 0; i < 200; i++) {
      switch (i % 5) {
        case 0: // yazar kasa fişiyle alış
          docs.add(doc(dir: Direction.purchase, type: DocType.receipt, cat: pick(Category.values)));
        case 1: // e-fatura alış (demirbaş dahil)
          docs.add(doc(dir: Direction.purchase, type: pick([DocType.eInvoice, DocType.eArchive]), cat: pick(Category.values)));
        case 2: // serbest meslek: alış ya da satış (stopaj)
          final l = [VatLine(rate: 20, base: money(1000, 50000), vat: 0)].map((x) => VatLine(rate: 20, base: x.base, vat: r2(x.base * 0.2))).toList();
          docs.add(doc(dir: pick(Direction.values), type: DocType.freelance, cat: Category.service, lines: l));
        case 3: // uygulamada kesilen satış faturası
          final items = [
            for (var k = 0; k <= rnd.nextInt(4); k++)
              InvoiceItem(name: 'Kalem $k & <özel>', qty: (1 + rnd.nextInt(20)).toDouble(), price: money(1, 3000), rate: pick([1, 10, 20])),
          ];
          docs.add(doc(dir: Direction.sale, type: pick([DocType.eArchive, DocType.eInvoice]), cat: Category.other, lines: linesOf(items), items: items));
        default: // cari hareket (nakit/banka/çek/senet, bir kısmı tahsil ya da karşılıksız)
          final credit = docs.where((d) => d.payment == Payment.credit).toList();
          if (credit.isEmpty) break;
          final d = pick(credit);
          final method = pick(MoveMethod.values);
          final status = method.paper ? pick(PaperStatus.values) : PaperStatus.settled;
          moves.add(Move(
            id: id(),
            companyId: company.id!,
            kind: d.isSale ? MoveKind.collection : MoveKind.payment,
            method: method,
            partyName: d.partyName!,
            partyTaxId: d.partyTaxId,
            date: _inYear(d.day.add(Duration(days: rnd.nextInt(20)))),
            amount: money(1, (d.total ?? 100) * 0.8),
            due: method.paper ? d.day.add(const Duration(days: 30)) : null,
            status: status == PaperStatus.bounced && d.isSale == false ? PaperStatus.settled : status,
            settledAt: method.paper && status != PaperStatus.open ? DateTime(2026, 12, 20) : null,
          ));
      }
    }
    for (var i = 0; i < 3; i++) {
      assets.add(Asset(id: id(), companyId: company.id!, name: 'Demirbaş $i', cost: money(5000, 200000), date: day(), life: pick([3, 4, 5, 10]), method: pick(DepMethod.values)));
    }
    for (var i = 0; i < 4; i++) {
      final start = DateTime(2026, 1 + rnd.nextInt(11), 1 + rnd.nextInt(28));
      staff.add(Employee(
        id: id(),
        companyId: company.id!,
        name: 'Çalışan $i',
        gross: pick([33030.0, money(33030, 80000), money(80000, 400000)]),
        start: rnd.nextBool() ? DateTime(2025, 1, 1) : start,
        end: rnd.nextInt(4) == 0 ? start.add(Duration(days: 40 + rnd.nextInt(100))) : null,
        incentive: Incentive.values[rnd.nextInt(Incentive.values.length)],
      ));
    }
  }
}
