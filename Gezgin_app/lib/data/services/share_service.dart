import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Dosyayı geçici klasöre yazıp Android paylaşma menüsünü açar.
class ShareService {
  Future<void> shareGpx({
    required String fileName,
    required String content,
    required String title,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(content);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/gpx+xml')],
        subject: title,
        text: '$title · Gezgin ile kaydedildi',
      ),
    );
  }
}
