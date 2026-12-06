// Veri setindeki fiş/fatura görsellerinin cihazdaki ham okumasını çıkarır (ML Kit karekod + yazı, satır birleştirme sonrası).
// Ölçüm cihazsız yapılır: test/dataset_test.dart. Akış (ayrıntı: tool/receipts_dataset.py):
//   python tool/receipts_dataset.py download && python tool/receipts_dataset.py embed
//   flutter test integration_test/dataset_ocr_test.dart -d <cihaz> > ocr.log
//   python tool/receipts_dataset.py collect ocr.log
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mizan/data/services/scan_service_io.dart';
import 'package:path_provider/path_provider.dart';

import 'dataset.g.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('veri seti: ham okuma', (t) async {
    final dir = await Directory('${(await getTemporaryDirectory()).path}/dataset').create(recursive: true);
    final text = TextRecognizer();
    final codes = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
    try {
      for (final e in datasetImages.entries) {
        final path = '${dir.path}/${e.key}';
        File(path).writeAsBytesSync(base64Decode(e.value));
        final input = InputImage.fromFilePath(path);
        final qr = [for (final b in await codes.processImage(input)) ?b.rawValue];
        final out = base64Encode(utf8.encode(jsonEncode({'file': e.key, 'rows': rowsOf(await text.processImage(input)), 'qr': qr})));
        // Uzun satırlar günlükte kesilmesin diye parça parça yazılır; collect birleştirir.
        const size = 600;
        final n = (out.length / size).ceil();
        for (var k = 0; k < n; k++) {
          // ignore: avoid_print
          print('DS|${e.key}|$k|$n|${out.substring(k * size, ((k + 1) * size).clamp(0, out.length))}');
        }
      }
    } finally {
      await text.close();
      await codes.close();
    }
  });
}
