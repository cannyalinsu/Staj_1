// İnternetten toplanmış fiş/fatura veri setiyle okuma ölçümü (test_data/receipts).
// manifest.json: kaynak, lisans, yazar ve görsele bakılarak yazılmış beklenen değerler (git'te).
// ocr.json: cihazdaki ML Kit'in ham okuması (git dışı; üretmek için integration_test/dataset_ocr_test.dart).
// Muhasebede en kötü sonuç, "emin değil" işareti olmadan yanlış değerdir: bu sayı 0 olmalı.
// Eksik ya da işaretli yanlış değeri kullanıcı fotoğrafa bakıp düzeltir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/qr_parser.dart';
import 'package:mizan/domain/read_result.dart';
import 'package:mizan/domain/receipt_parser.dart';

/// ScanService.read ile aynı sıra: önce karekod, sonra yazı.
ReadResult readOf(Map<String, dynamic> o) {
  for (final q in (o['qr'] as List).cast<String>()) {
    final r = parseQr(q);
    if (r != null) return r;
  }
  final rows = o['rows'] as String;
  if (rows.trim().isEmpty) return const ReadResult(source: DocSource.manual, uncertain: {'seller', 'taxId', 'date', 'number', 'total', 'lines'});
  return parseReceipt(rows);
}

void main() {
  final dir = Directory('test_data/receipts');
  final ocrFile = File('${dir.path}/ocr.json');
  final skip = ocrFile.existsSync() ? null : 'ocr.json yok (cihazda integration_test/dataset_ocr_test.dart çalıştır)';

  test('veri seti: sessiz yanlış yok, doğru okuma oranı düşmez', () {
    final manifest = (jsonDecode(File('${dir.path}/manifest.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();
    final ocr = {for (final o in (jsonDecode(ocrFile.readAsStringSync()) as List).cast<Map<String, dynamic>>()) o['file']: o};
    const fields = ['total', 'date', 'taxId'];
    final score = {for (final f in fields) f: {'doğru': 0, 'işaretli': 0, 'sessiz yanlış': 0}};
    final silent = <String>[], report = <String>[];

    for (final m in manifest) {
      final o = ocr[m['file']];
      if (o == null) continue;
      final r = readOf(o);
      final expect = (m['expect'] as Map).cast<String, Object?>();
      final got = {
        'total': r.total,
        'date': r.date?.toIso8601String().substring(0, 10),
        'taxId': r.partyTaxId,
      };
      final marks = <String>[];
      for (final f in fields) {
        if (!expect.containsKey(f)) continue;
        final want = expect[f], have = got[f];
        final ok = want is num && have is num ? (want - have).abs() < 0.005 : '$want' == '$have';
        final kind = ok ? 'doğru' : (have == null || r.uncertain.contains(f) ? 'işaretli' : 'sessiz yanlış');
        score[f]![kind] = score[f]![kind]! + 1;
        if (kind == 'sessiz yanlış') silent.add('${m['file']} $f: beklenen $want, okunan $have');
        marks.add('$f:${ok ? '+' : kind == 'işaretli' ? '?' : '!'}');
      }
      report.add('${m['file']} ${marks.join(' ')}  (${m['title']})');
    }
    // ignore: avoid_print
    print('${report.join('\n')}\n$score${silent.isEmpty ? '' : '\nSESSİZ YANLIŞ:\n${silent.join('\n')}'}');
    expect(silent, isEmpty);
    // Mandal: düzeltmelerden sonra ulaşılan doğru sayıları; düşerse kırmızı.
    expect(score['total']!['doğru'], greaterThanOrEqualTo(12));
    expect(score['date']!['doğru'], greaterThanOrEqualTo(13));
  }, skip: skip);
}
