import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Nota eklenen fotoğrafları uygulamanın kendi klasöründe saklar.
///
/// Fotoğraf galeriden silinse bile notta kalsın diye kopyası alınır.
/// Veritabanında sadece dosya adı tutulur; tam yol buradan bulunur.
class ImageStorageService {
  ImageStorageService({this._directory});

  static const _folderName = 'note_images';

  Directory? _directory;
  final _random = Random();

  /// Fotoğraf klasörünü hazırlar. Uygulama açılırken bir kez çağrılır.
  Future<void> init() async {
    final dir = _directory ??= Directory(
      p.join((await getApplicationDocumentsDirectory()).path, _folderName),
    );
    await dir.create(recursive: true);
  }

  Directory get _dir {
    final dir = _directory;
    if (dir == null) throw StateError('ImageStorageService.init() çağrılmadı.');
    return dir;
  }

  /// Dosya adına karşılık gelen dosya.
  File file(String name) => File(p.join(_dir.path, name));

  /// [sourcePath]'teki fotoğrafı kopyalar ve yeni dosya adını döndürür.
  Future<String> save(String sourcePath) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final name = '${DateTime.now().millisecondsSinceEpoch}_'
        '${_random.nextInt(1 << 32).toRadixString(36)}${ext.isEmpty ? '.jpg' : ext}';
    await File(sourcePath).copy(file(name).path);
    return name;
  }

  /// Hiçbir notta kullanılmayan dosyaları siler.
  ///
  /// Not silinince fotoğrafı hemen silmiyoruz, çünkü kullanıcı "Geri al"
  /// diyebilir. Bunun yerine uygulama her açıldığında artıklar temizlenir.
  Future<int> deleteUnused(Set<String> usedNames) async {
    var deleted = 0;
    await for (final entity in _dir.list()) {
      if (entity is File && !usedNames.contains(p.basename(entity.path))) {
        await entity.delete();
        deleted++;
      }
    }
    return deleted;
  }
}
