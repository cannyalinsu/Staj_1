import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Nota eklenen dosyaları (fotoğraf, PDF) uygulamanın kendi klasöründe saklar.
///
/// Dosya telefonun başka bir yerinden silinse bile notta kalsın diye kopyası
/// alınır. Veritabanında sadece dosya adı tutulur; tam yol buradan bulunur.
abstract class FileStorageService {
  FileStorageService({this._directory});

  /// Uygulama belgeleri altındaki klasör adı.
  String get folderName;

  /// Uzantı bilinmiyorsa kullanılacak olan (ör. '.jpg').
  String get defaultExtension;

  Directory? _directory;
  final _random = Random();

  /// Klasörü hazırlar. Uygulama açılırken bir kez çağrılır.
  Future<void> init() async {
    final dir = _directory ??= Directory(
      p.join((await getApplicationDocumentsDirectory()).path, folderName),
    );
    await dir.create(recursive: true);
  }

  Directory get _dir {
    final dir = _directory;
    if (dir == null) throw StateError('$runtimeType.init() çağrılmadı.');
    return dir;
  }

  /// Dosya adına karşılık gelen dosya.
  File file(String name) => File(p.join(_dir.path, name));

  String _newName(String extension) {
    final ext = extension.isEmpty ? defaultExtension : extension.toLowerCase();
    return '${DateTime.now().millisecondsSinceEpoch}_'
        '${_random.nextInt(1 << 32).toRadixString(36)}$ext';
  }

  /// [sourcePath]'teki dosyayı kopyalar ve yeni dosya adını döndürür.
  Future<String> save(String sourcePath) async {
    final name = _newName(p.extension(sourcePath));
    await File(sourcePath).copy(file(name).path);
    return name;
  }

  /// Yolu olmayan kaynaklar için: [write] verilen hedef dosyaya içeriği yazar.
  Future<String> saveWith(
    String extension,
    Future<void> Function(File destination) write,
  ) async {
    final name = _newName(extension);
    final destination = file(name);
    try {
      await write(destination);
    } catch (_) {
      // Yarım kalan dosyayı bırakma.
      if (await destination.exists()) await destination.delete();
      rethrow;
    }
    return name;
  }

  /// Hiçbir notta kullanılmayan dosyaları siler.
  ///
  /// Not silinince dosyayı hemen silmiyoruz, çünkü kullanıcı "Geri al"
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

/// Nota eklenen fotoğraflar.
class ImageStorageService extends FileStorageService {
  ImageStorageService({super.directory});

  @override
  String get folderName => 'note_images';

  @override
  String get defaultExtension => '.jpg';
}

/// Nota eklenen PDF dosyaları.
class PdfStorageService extends FileStorageService {
  PdfStorageService({super.directory});

  @override
  String get folderName => 'note_pdfs';

  @override
  String get defaultExtension => '.pdf';
}
