import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/document.dart';
import '../../domain/ocr_rows.dart';
import '../../domain/qr_parser.dart';
import '../../domain/read_result.dart';
import '../../domain/receipt_parser.dart';

/// Kamera/galeri + cihaz üstü okuma (ML Kit). Görüntü sunucuya gitmez.
class ScanService {
  /// Belge tarayıcı (kenar bulma, düzeltme). Vazgeçilirse null.
  Future<String?> scan() async {
    final scanner = DocumentScanner(options: DocumentScannerOptions(isGalleryImport: true));
    try {
      final r = await scanner.scanDocument();
      final path = r.images?.firstOrNull;
      return path == null ? null : await _keep(path);
    } catch (_) {
      return null;
    } finally {
      await scanner.close();
    }
  }

  Future<String?> pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400);
    return x == null ? null : _keep(x.path);
  }

  /// Önce karekod, yoksa yazı.
  Future<ReadResult> read(String path) async {
    final input = InputImage.fromFilePath(path);
    final barcodes = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
    try {
      for (final b in await barcodes.processImage(input)) {
        final r = b.rawValue == null ? null : parseQr(b.rawValue!);
        if (r != null) return r;
      }
    } finally {
      await barcodes.close();
    }
    final text = TextRecognizer();
    try {
      final t = await text.processImage(input);
      if (t.text.trim().isEmpty) {
        return const ReadResult(source: DocSource.manual, uncertain: {'seller', 'taxId', 'date', 'number', 'total', 'lines'});
      }
      final first = parseReceipt(rowsOf(t));
      // İkinci okuma: aynı fişin büyütülmüş kopyası. ML Kit kodlamaya göre rakam değiştirebiliyor; iki okumada
      // farklı çıkan alan "kontrol et" olur (veri setinde 1,5 kat büyütme gereksiz işaret üretmedi).
      final alt = await compute(_variant, path);
      if (alt == null) return first;
      final f = File(p.join((await getTemporaryDirectory()).path, 'ikinci_okuma.jpg'));
      try {
        await f.writeAsBytes(alt);
        return crossCheck(first, parseReceipt(rowsOf(await text.processImage(InputImage.fromFilePath(f.path)))));
      } finally {
        if (await f.exists()) await f.delete();
      }
    } finally {
      await text.close();
    }
  }

  /// Görüntüyü uygulama klasörüne kopyalar.
  Future<String> _keep(String path) async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'belgeler'));
    await dir.create(recursive: true);
    final out = p.join(dir.path, '${DateTime.now().microsecondsSinceEpoch}${p.extension(path).isEmpty ? '.jpg' : p.extension(path)}');
    await File(path).copy(out);
    return out;
  }

  /// Hiçbir belgenin kullanmadığı görüntüleri siler.
  Future<void> sweep(Set<String> used) async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'belgeler'));
    if (!await dir.exists()) return;
    await for (final f in dir.list()) {
      if (f is File && !used.contains(f.path)) await f.delete();
    }
  }
}

/// ML Kit sütunları ayrı blok verir ("TOPLAM" ile "*276,00" ayrı düşer); eğik fotoğrafı da düzelterek
/// satırları birleştirir (bkz. [joinRows]).
String rowsOf(RecognizedText t) => joinRows([
  for (final b in t.blocks)
    for (final l in b.lines) _ocrLine(l),
]);

OcrLine _ocrLine(TextLine l) {
  final box = l.boundingBox;
  final c = l.cornerPoints;
  var angle = 0.0, width = box.width, height = box.height;
  if (c.length == 4) {
    final dx = (c[1].x - c[0].x).toDouble(), dy = (c[1].y - c[0].y).toDouble();
    angle = atan2(dy, dx);
    width = sqrt(dx * dx + dy * dy);
    final hx = (c[3].x - c[0].x).toDouble(), hy = (c[3].y - c[0].y).toDouble();
    height = sqrt(hx * hx + hy * hy);
  }
  return OcrLine(l.text, box.center.dx, box.center.dy, height, width: width, angle: angle);
}

/// İkinci okuma için kopya: 1,5 kat büyütülmüş; çok büyük fotoğrafta bellek için küçültülmüş. Açılamazsa null.
Uint8List? _variant(String path) {
  final im = img.decodeImage(File(path).readAsBytesSync());
  if (im == null) return null;
  final w = im.width * 1.5 <= 2400 ? (im.width * 1.5).round() : (im.width * 0.75).round();
  return img.encodeJpg(img.copyResize(im, width: w), quality: 90);
}
