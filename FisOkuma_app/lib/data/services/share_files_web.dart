import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<void> clearShared() async {}

/// Web'de her dosya tarayıcının indirme klasörüne iner.
Future<bool> shareFiles(List<(String name, List<int> bytes)> files, String mime, {String? title}) async {
  for (final (name, bytes) in files) {
    final blob = web.Blob([Uint8List.fromList(bytes).toJS].toJS, web.BlobPropertyBag(type: mime));
    final url = web.URL.createObjectURL(blob);
    (web.HTMLAnchorElement()
          ..href = url
          ..download = name)
        .click();
    // Hemen geri alınırsa bazı tarayıcılar indirmeyi başlatmadan iptal ediyor.
    Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  }
  return true;
}
