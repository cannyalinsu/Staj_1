import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:staj1_app/data/services/image_storage_service.dart';

void main() {
  late Directory root;
  late ImageStorageService storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('image_storage_test');
    storage = ImageStorageService(
      directory: Directory(p.join(root.path, 'images')),
    );
    await storage.init();
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> makeSource(String name) async {
    final file = File(p.join(root.path, name));
    await file.writeAsString('fotoğraf verisi $name');
    return file.path;
  }

  test(
    'fotoğraf uygulama klasörüne kopyalanır, kaynağı silinse de kalır',
    () async {
      final source = await makeSource('kamera.jpg');

      final name = await storage.save(source);
      await File(source).delete();

      expect(p.extension(name), '.jpg');
      expect(
        await storage.file(name).readAsString(),
        'fotoğraf verisi kamera.jpg',
      );
    },
  );

  test('aynı fotoğraf iki kez eklenince iki ayrı dosya olur', () async {
    final source = await makeSource('a.png');
    final first = await storage.save(source);
    final second = await storage.save(source);

    expect(first, isNot(second));
  });

  test('hiçbir notta kullanılmayan dosyalar temizlenir', () async {
    final keep = await storage.save(await makeSource('keep.jpg'));
    final orphan = await storage.save(await makeSource('orphan.jpg'));

    final deleted = await storage.deleteUnused({keep});

    expect(deleted, 1);
    expect(await storage.file(keep).exists(), isTrue);
    expect(await storage.file(orphan).exists(), isFalse);
  });

  test('yolu olmayan kaynaktan (akıştan) PDF kaydedilir', () async {
    final pdfs = PdfStorageService(
      directory: Directory(p.join(root.path, 'pdfs')),
    );
    await pdfs.init();

    final name = await pdfs.saveWith(
      '.PDF',
      (dest) => dest.writeAsString('%PDF-1.7'),
    );

    expect(name, endsWith('.pdf'));
    expect(await pdfs.file(name).readAsString(), '%PDF-1.7');
  });

  test('yazma yarıda kalırsa yarım dosya bırakılmaz', () async {
    final pdfs = PdfStorageService(
      directory: Directory(p.join(root.path, 'pdfs')),
    );
    await pdfs.init();

    await expectLater(
      pdfs.saveWith('.pdf', (dest) async {
        await dest.writeAsString('yarım');
        throw const FileSystemException('bağlantı koptu');
      }),
      throwsA(isA<FileSystemException>()),
    );
    expect(await Directory(p.join(root.path, 'pdfs')).list().isEmpty, isTrue);
  });
}
