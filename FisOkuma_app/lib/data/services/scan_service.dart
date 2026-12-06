import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/document.dart';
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
      return parseReceipt(rowsOf(t));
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

/// ML Kit sütunları ayrı blok verir ("TOPLAM" ile "*276,00" ayrı düşer).
/// Satırları dikey merkezlerine göre kümeleyip soldan sağa birleştirir.
String rowsOf(RecognizedText t) {
  final lines = [for (final b in t.blocks) ...b.lines]..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));
  final rows = <List<TextLine>>[];
  for (final l in lines) {
    final box = l.boundingBox;
    final row = rows.isEmpty ? null : rows.last;
    if (row != null) {
      final ref = row.first.boundingBox;
      if ((box.center.dy - ref.center.dy).abs() < ref.height * 0.6) {
        row.add(l);
        continue;
      }
    }
    rows.add([l]);
  }
  return [
    for (final r in rows) (r..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left))).map((l) => l.text).join(' '),
  ].join('\n');
}
