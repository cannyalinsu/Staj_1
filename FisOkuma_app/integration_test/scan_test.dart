// Cihazda gerçek okuma hattı (ML Kit karekod + yazı → ayrıştırıcı).
// Görseller ve beklenen değerler fixtures.g.dart'ta gömülü (üretmek için: python tool/make_fixtures.py <klasör>).
// Çalıştırma: flutter test integration_test/scan_test.dart -d <cihaz>
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mizan/data/services/scan_service_io.dart';
import 'package:path_provider/path_provider.dart';

import 'fixtures.g.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('fiş ve faturaları doğru ve tutarlı okur (her biri 3 kez)', (t) async {
    final dir = await Directory('${(await getTemporaryDirectory()).path}/fixtures').create(recursive: true);
    for (final e in fixtureImages.entries) {
      File('${dir.path}/${e.key}').writeAsBytesSync(base64Decode(e.value));
    }
    final cases = (jsonDecode(fixtureCases) as List).cast<Map<String, dynamic>>();
    final scan = ScanService();
    final problems = <String>[];

    for (final c in cases) {
      final file = c['file'] as String;
      String? first;
      for (var k = 0; k < 3; k++) {
        final r = await scan.read('${dir.path}/$file');
        final rates = r.lines.map((l) => l.rate).toList()..sort();
        final got = [r.partyTaxId, r.date, r.total, rates, r.type.name, r.payment?.name, r.number, r.category?.name].join(' | ');
        if (k == 0) {
          first = got;
          debugPrint('OKUMA $file → $got · emin değil: ${r.uncertain.join(',')}');
          void check(String what, Object? want, Object? have) {
            if (want != null && '$want' != '$have') problems.add('$file $what: beklenen $want, okunan $have');
          }

          check('vergi no', c['taxId'], r.partyTaxId);
          check('tarih', c['date'], r.date?.toIso8601String().substring(0, 10));
          check('toplam', c['total'], r.total);
          check('oranlar', c['rates'], rates);
          check('ödeme', c['payment'], r.payment?.name);
          check('tür', c['type'], c['type'] == null ? null : r.type.name);
          check('belge no', c['number'], c['number'] == null ? null : r.number);
          check('kategori', c['category'], c['category'] == null ? null : r.category?.name);
          final sum = r.lines.fold(0.0, (a, l) => a + l.gross);
          if (r.total != null && (sum - r.total!).abs() > 0.02) problems.add('$file KDV satırları toplamı tutmuyor: $sum ≠ ${r.total}');
        } else if (got != first) {
          problems.add('$file tekrar $k farklı: $got');
        }
      }
    }
    debugPrint(problems.isEmpty ? 'SORUN YOK (${cases.length} belge × 3)' : 'SORUNLAR:\n${problems.join('\n')}');
    expect(problems, isEmpty);
  });
}
