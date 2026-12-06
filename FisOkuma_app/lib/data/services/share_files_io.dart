import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<Directory> _shareDir() async => Directory(p.join((await getTemporaryDirectory()).path, 'paylasim'));

/// Paylaşılan mali dosyaları (PDF, XML, CSV) önbellekten siler. Açılışta, çıkışta ve her yeni paylaşımda çağrılır;
/// paylaşımdan hemen sonra silinmez çünkü alan uygulama dosyayı geç okuyabilir.
Future<void> clearShared() async {
  try {
    final dir = await _shareDir();
    if (await dir.exists()) await dir.delete(recursive: true);
    // Eski sürümler doğrudan geçici klasöre yazıyordu.
    await for (final f in dir.parent.list()) {
      if (f is File && RegExp(r'\.(pdf|xml|csv)$').hasMatch(f.path)) await f.delete();
    }
  } catch (_) {}
}

/// Dosyaları paylaşım klasörüne yazıp (öncekiler silinir) paylaşım penceresini açar.
/// Kullanıcı pencereyi kapattıysa false.
Future<bool> shareFiles(List<(String name, List<int> bytes)> files, String mime, {String? title}) async {
  await clearShared();
  final dir = await (await _shareDir()).create(recursive: true);
  final out = <XFile>[];
  for (final (name, bytes) in files) {
    final file = File(p.join(dir.path, name.replaceAll(RegExp(r'[^\w.\-çğıöşüÇĞİÖŞÜ]+'), '_')));
    await file.writeAsBytes(bytes);
    out.add(XFile(file.path, mimeType: mime));
  }
  final r = await SharePlus.instance.share(ShareParams(files: out, title: title));
  return r.status != ShareResultStatus.dismissed;
}
