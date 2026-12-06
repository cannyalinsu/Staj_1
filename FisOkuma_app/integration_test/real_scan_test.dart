// İnternetten alınmış gerçek fiş fotoğraflarıyla okuma (Wikimedia Commons, Category:Receipts_of_Turkey, CC BY-SA 4.0).
// Görseller real.g.dart'ta gömülü ve git dışında (lisans ve boyut). Üretmek için: python tool/real_fixtures.py
// Çalıştırma: flutter test integration_test/real_scan_test.dart -d <cihaz>
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mizan/data/services/scan_service_io.dart';
import 'package:path_provider/path_provider.dart';

import 'real.g.dart';

// Beklenen değerler görsellere bakılarak elle yazıldı. 'known': OCR'ın geçerli ama yanlış okuduğu, ayrıştırıcının
// onaramayacağı alanlar (2018 → 2012, 0047 → B047); yazdırılır ama testi düşürmez.
const _cases = [
  // Media Markt e-Arşiv faturası 2018, nokta vuruşlu mor baskı (Satirdan kahraman).
  {'file': 'mediamarkt.jpg', 'taxId': '6130636884', 'date': '2018-03-25', 'total': 15.99, 'rates': [18], 'payment': 'card', 'known': ['tarih']},
  // Samsunspor otopark fişi 2016 (Cobija).
  {'file': 'otopark.jpg', 'taxId': '7420442321', 'date': '2016-02-08', 'total': 4.0, 'rates': [18], 'payment': 'cash', 'number': '0047', 'known': ['belge no']},
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('gerçek fiş fotoğraflarını doğru ve tutarlı okur (her biri 3 kez)', (t) async {
    final dir = await Directory('${(await getTemporaryDirectory()).path}/real').create(recursive: true);
    for (final e in realImages.entries) {
      File('${dir.path}/${e.key}').writeAsBytesSync(base64Decode(e.value));
    }
    final scan = ScanService();
    final problems = <String>[], known = <String>[];

    for (final c in _cases) {
      final file = c['file'] as String;
      final path = '${dir.path}/$file';
      final recognizer = TextRecognizer();
      debugPrint('SATIRLAR $file:\n${rowsOf(await recognizer.processImage(InputImage.fromFilePath(path)))}');
      await recognizer.close();
      String? first;
      for (var k = 0; k < 3; k++) {
        final r = await scan.read(path);
        final rates = r.lines.map((l) => l.rate).toList()..sort();
        final got = [r.partyTaxId, r.date, r.total, rates, r.payment?.name, r.number].join(' | ');
        if (k == 0) {
          first = got;
          debugPrint('OKUMA $file → $got · emin değil: ${r.uncertain.join(',')}');
          void check(String what, Object? want, Object? have) {
            if (want == null || '$want' == '$have') return;
            final msg = '$file $what: beklenen $want, okunan $have';
            (((c['known'] as List?)?.contains(what) ?? false) ? known : problems).add(msg);
          }

          check('vergi no', c['taxId'], r.partyTaxId);
          check('tarih', c['date'], r.date?.toIso8601String().substring(0, 10));
          check('toplam', c['total'], r.total);
          check('oranlar', c['rates'], rates);
          check('ödeme', c['payment'], r.payment?.name);
          check('belge no', c['number'], c['number'] == null ? null : r.number);
          final sum = r.lines.fold(0.0, (a, l) => a + l.gross);
          if (r.total != null && (sum - r.total!).abs() > 0.02) problems.add('$file KDV satırları toplamı tutmuyor: $sum ≠ ${r.total}');
        } else if (got != first) {
          problems.add('$file tekrar $k farklı: $got');
        }
      }
    }
    if (known.isNotEmpty) debugPrint('BİLİNEN:\n${known.join('\n')}');
    debugPrint(problems.isEmpty ? 'SORUN YOK (${_cases.length} belge × 3)' : 'SORUNLAR:\n${problems.join('\n')}');
    expect(problems, isEmpty);
  });
}
