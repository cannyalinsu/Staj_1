// Muhasebe programına aktarım dosyası: hazır biçimler ve müşavirin ayarladığı biçim.
// "Fiş aktarımı" biçimi yaygın bir programın Excel Veri Aktarımı ekranından tahmin edildi (alanlar, ; ayraç,
// Fiş No + Fiş Tarihi ile gruplama, dosya başına 50 fiş, fiş başına 400 satır). Kesin şablon gelince burası güncellenir.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/export.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/posting.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const company = Company(id: 'c', name: 'Yılmaz Gıda', taxId: '1234567890');

Doc doc(int day, double gross, {String? number, String party = 'Selçuk Ecza', DocType type = DocType.eInvoice, int rate = 20}) => Doc(
  id: 'd$day$number',
  companyId: 'c',
  type: type,
  partyName: party,
  partyTaxId: '7420442321',
  number: number,
  date: DateTime(2026, 5, day),
  total: gross,
  payment: Payment.credit,
  createdAt: DateTime(2026, 5, day),
  status: DocStatus.approved,
  lines: [VatLine.fromGross(rate, gross)],
);

List<List<String>> rows(String csv, String sep) => [for (final l in const LineSplitter().convert(csv)) l.split(sep)];

void main() {
  group('fiş aktarımı biçimi (varsayılan)', () {
    const l = ExportLayout.fisAktarim;

    test('başlık, sütun sırası, tarih ve tutar biçimi', () {
      final f = journalFiles([doc(9, 1234.5, number: 'G7K2022000101520')], company, const PostingConfig(), l);
      expect(f, hasLength(1));
      final r = rows(f.single, ';');
      expect(r.first, ['Fiş No', 'Fiş Tarihi', 'Hesap Kodu', 'Evrak No', 'Evrak Tarihi', 'Açıklama', 'Borç', 'Alacak', 'Miktar', 'Belge Türü']);
      final first = r[1];
      expect(first[0], '1');
      expect(first[1], '09.05.2026');
      expect(first[3], 'G7K2022000101520');
      expect(first[4], '09.05.2026');
      expect(first[9], 'EF');
      // Binlik ayırıcı yok, ondalık virgül; boş tutar 0,00 (zorunlu alan).
      final amounts = [for (final x in r.skip(1)) ...[x[6], x[7]]];
      expect(amounts, contains('1234,50'));
      expect(amounts, contains('0,00'));
      expect(amounts.every((a) => RegExp(r'^\d+,\d{2}$').hasMatch(a)), isTrue, reason: '$amounts');
    });

    test('her fişte borç = alacak; dosya başına en çok 50 fiş, numara dosyalar arasında sürer', () {
      final docs = [for (var i = 0; i < 120; i++) doc(1 + i % 28, 100.0 + i, number: 'N$i')];
      final f = journalFiles(docs, company, const PostingConfig(), l);
      expect(f, hasLength(3));
      final nos = <String>{};
      for (final file in f) {
        final body = rows(file, ';').skip(1);
        final byFis = <String, List<double>>{};
        for (final x in body) {
          final s = byFis.putIfAbsent('${x[0]}|${x[1]}', () => [0, 0]);
          s[0] += double.parse(x[6].replaceAll(',', '.'));
          s[1] += double.parse(x[7].replaceAll(',', '.'));
        }
        expect(byFis.length, lessThanOrEqualTo(50));
        for (final s in byFis.values) {
          expect((s[0] - s[1]).abs(), lessThan(0.005));
        }
        nos.addAll(body.map((x) => x[0]));
      }
      expect(nos, hasLength(120)); // belge başına fiş, numaralar tekrar etmez
    });

    test('günlük fiş: aynı günün belgeleri tek fiş, 400 satırı aşınca yeni fiş', () {
      final day = l.copyWith(group: FisGroup.day);
      final two = rows(journalFiles([doc(3, 50, number: 'A'), doc(3, 60, number: 'B'), doc(4, 70, number: 'C')], company, const PostingConfig(), day).single, ';').skip(1);
      expect({for (final x in two) if (x[1] == '03.05.2026') x[0]}, hasLength(1));
      expect({for (final x in two) x[0]}, hasLength(2));
      final many = rows(journalFiles([for (var i = 0; i < 200; i++) doc(5, 10, number: 'M$i')], company, const PostingConfig(), day).single, ';').skip(1);
      final perFis = <String, int>{};
      for (final x in many) {
        perFis[x[0]] = (perFis[x[0]] ?? 0) + 1;
      }
      expect(perFis.values.every((n) => n <= 400), isTrue, reason: '$perFis');
      expect(perFis.length, greaterThan(1));
    });
  });

  group('müşavirin ayarladığı biçim', () {
    test('sütun seçimi ve sırası, başlık adı, ayraç, ondalık nokta, başlıksız, boş tutar', () {
      final l = ExportLayout.fisAktarim.copyWith(
        columns: const [
          ExportColumn(ExportField.account, 'HESAP'),
          ExportColumn(ExportField.debit, 'B'),
          ExportColumn(ExportField.credit, 'A'),
          ExportColumn(ExportField.fisDate, 'T'),
        ],
        separator: ',',
        decimalComma: false,
        header: false,
        zeroBlank: true,
        dateSep: '/',
      );
      final r = rows(journalFiles([doc(9, 120, number: 'X')], company, const PostingConfig(), l).single, ',');
      expect(r.every((x) => x.length == 4), isTrue);
      expect(r.first[3], '09/05/2026'); // başlık yok, ilk satır veri
      expect([for (final x in r) ...[x[1], x[2]]], containsAll(['120.00', '']));
    });

    test('hesap kodu eşleme ve belge türü kodları', () {
      final l = ExportLayout.fisAktarim.copyWith(accountMap: const {'191': '191.08', '320': '320.01.001'}, docTypeCodes: const {DocType.eInvoice: 'EFT'});
      final r = rows(journalFiles([doc(9, 120, number: 'X')], company, const PostingConfig(), l).single, ';').skip(1).toList();
      final codes = r.map((x) => x[2]).toSet();
      expect(codes, containsAll(['191.08', '320.01.001']));
      expect(codes, isNot(contains('191')));
      expect(r.every((x) => x[9] == 'EFT'), isTrue);
    });

    test('ayar JSON olarak saklanıp geri okunur; bozuk değer varsayılana döner', () {
      final l = ExportLayout.fisAktarim.copyWith(separator: '\t', accountMap: const {'100': '100.01'}, maxFis: 30, cp1254: false);
      expect(ExportLayout.fromJson(l.toJson()).toJson(), l.toJson());
      expect(ExportLayout.decode('{bozuk').toJson(), ExportLayout.fisAktarim.toJson());
      expect(ExportLayout.decode(null).toJson(), ExportLayout.fisAktarim.toJson());
    });

    test('formül gibi başlayan açıklama etkisiz, ayraç içeren hücre tırnaklı', () {
      final r = journalFiles([doc(9, 120, number: 'X', party: '=HYPERLINK("x");a')], company, const PostingConfig(), ExportLayout.fisAktarim).single;
      expect(r, contains('"\'=HYPERLINK(""x"");a'));
    });
  });

  test('karakter kodlaması: Windows-1254 Türkçe harfler, UTF-8 BOM ile', () {
    expect(exportBytes('ĞÜŞİÖÇğüşıöç', cp1254: true), [0xD0, 0xDC, 0xDE, 0xDD, 0xD6, 0xC7, 0xF0, 0xFC, 0xFE, 0xFD, 0xF6, 0xE7]);
    expect(exportBytes('a€', cp1254: true), [0x61, 0x80]);
    expect(exportBytes('a', cp1254: false), [0xEF, 0xBB, 0xBF, 0x61]);
  });

  test('genel yevmiye biçimi eski dosyayla aynı sütunlar', () {
    final r = rows(journalFiles([doc(9, 120, number: 'X')], company, const PostingConfig(), ExportLayout.general).single, ';');
    expect(r.first, ['Fiş Sıra', 'Tarih', 'Hesap Kodu', 'Hesap Adı', 'Açıklama', 'Borç', 'Alacak', 'Belge Türü', 'Belge No', 'Karşı taraf VKN/TCKN']);
    expect(r[1][7], 'e-Fatura');
  });

  test('ayar telefonda saklanır; yeniden açınca aynı, sıfırlanınca varsayılan', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final store = await SqliteStore.open(path: inMemoryDatabasePath);
    final ledger = Ledger(store, null);
    await ledger.load();
    expect(ledger.exportLayout.toJson(), ExportLayout.fisAktarim.toJson());
    await ledger.setExportLayout(ExportLayout.fisAktarim.copyWith(separator: ',', accountMap: const {'191': '191.08'}));
    final again = Ledger(store, null);
    await again.load();
    expect(again.exportLayout.separator, ',');
    expect(again.exportLayout.accountMap, {'191': '191.08'});
    await again.setExportLayout(null);
    expect(again.exportLayout.toJson(), ExportLayout.fisAktarim.toJson());
  });
}
