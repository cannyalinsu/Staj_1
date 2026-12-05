import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../domain/file_names.dart';

/// Gelen dosyaların yazıldığı yer.
abstract interface class FileStore {
  Future<IncomingFile> create(String name, int size);
}

abstract interface class IncomingFile {
  Future<void> write(Uint8List data);

  /// Dosyayı tamamlar; kaydedildiği yeri döner.
  Future<String> finish();

  /// Yarım dosyayı siler.
  Future<void> abort();
}

/// Bir klasöre yazar: önce gizli ".part" dosyasına, bitince asıl adına.
/// [publish] verilirse bitmiş dosya ona teslim edilir (Android'de
/// İndirilenler'e taşıma).
class DirectoryFileStore implements FileStore {
  DirectoryFileStore(this.dir, {this.publish, this.onSaved});

  final Directory dir;
  final Future<String> Function(File file, String name)? publish;

  /// Dosya yerine konunca (ör. Windows'ta "internetten geldi" işareti).
  final Future<void> Function(String path)? onSaved;

  @override
  Future<IncomingFile> create(String name, int size) async {
    await dir.create(recursive: true);
    final tag = Random().nextInt(1 << 32).toRadixString(16);
    final part = File('${dir.path}${Platform.pathSeparator}.kopru-$tag.part');
    final raf = await part.open(mode: FileMode.write);
    return _DirectoryFile(this, part, raf, safeFileName(name));
  }

  /// Var olanın üstüne yazmamak için numaralı ad seçer.
  File unique(String name) {
    for (var n = 0; ; n++) {
      final f = File(
        '${dir.path}${Platform.pathSeparator}${numberedName(name, n)}',
      );
      if (!f.existsSync()) return f;
    }
  }
}

class _DirectoryFile implements IncomingFile {
  _DirectoryFile(this.store, this.part, this.raf, this.name);

  final DirectoryFileStore store;
  final File part;
  final RandomAccessFile raf;
  final String name;
  var _closed = false;

  @override
  Future<void> write(Uint8List data) => raf.writeFrom(data);

  @override
  Future<String> finish() async {
    await _close();
    final publish = store.publish;
    if (publish != null) return publish(part, name);
    final target = store.unique(name);
    await part.rename(target.path);
    await store.onSaved?.call(target.path);
    return target.path;
  }

  @override
  Future<void> abort() async {
    await _close();
    if (await part.exists()) await part.delete();
  }

  Future<void> _close() async {
    if (_closed) return;
    _closed = true;
    await raf.close();
  }
}
