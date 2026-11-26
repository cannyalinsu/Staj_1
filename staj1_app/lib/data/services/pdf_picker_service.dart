import 'dart:io';

import 'package:file_picker/file_picker.dart';

/// Kullanıcının seçtiği PDF: adı ve içeriğini bir dosyaya yazan fonksiyon.
///
/// Dosya seçici her zaman bir dosya yolu vermez (ör. Google Drive'dan
/// seçilen dosyalar), bu yüzden içerik akış olarak kopyalanır.
class PickedPdf {
  const PickedPdf({required this.name, required this.writeTo});

  /// Dosyanın görünen adı (ör. "Fizik ders notları.pdf").
  final String name;
  final Future<void> Function(File destination) writeTo;
}

/// Telefonun dosya seçicisini açıp bir PDF seçtirir. Vazgeçilirse `null`.
class PdfPickerService {
  Future<PickedPdf?> pick() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty) return null;
    final picked = files.first;
    return PickedPdf(
      name: picked.name,
      writeTo: (destination) async {
        final sink = destination.openWrite();
        try {
          await sink.addStream(picked.readAsByteStream());
        } finally {
          await sink.close();
        }
      },
    );
  }
}
