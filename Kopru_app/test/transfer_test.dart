import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/transfer/file_store.dart';
import 'package:kopru/data/transfer/transfer_engine.dart';
import 'package:kopru/domain/file_names.dart';
import 'package:kopru/domain/models/transfer.dart';
import 'package:kopru/domain/protocol/packet.dart';

/// İki motor, aradaki kanal kodlanıp çözülerek (gerçek çerçeve gibi).
class Pair {
  Pair(Directory root, {int maxSize = 4 << 30}) {
    a = TransferEngine(
      send: (p) => _deliver(p, () => b),
      store: DirectoryFileStore(Directory('${root.path}/a')),
    );
    b = TransferEngine(
      send: (p) => _deliver(p, () => a),
      store: DirectoryFileStore(Directory('${root.path}/b')),
      maxSize: maxSize,
    );
  }

  late final TransferEngine a;
  late final TransferEngine b;

  /// Aktarılan paketler; testler araya girip kanal kesebilir.
  void Function(Packet p)? spy;

  Future<void> _deliver(Packet p, TransferEngine Function() to) async {
    spy?.call(p);
    final copy = Packet.decode(p.encode());
    scheduleMicrotask(() => to().handle(copy));
  }
}

Future<Transfer> settled(TransferEngine e, String key) async {
  bool over(Transfer t) => t.key == key && !t.active;
  final now = e.transfers.where(over);
  if (now.isNotEmpty) return now.first;
  return e.changes.firstWhere(over).timeout(const Duration(seconds: 10));
}

void main() {
  late Directory root;
  setUp(() async => root = await Directory.systemTemp.createTemp('kopru_t'));
  tearDown(() async => root.delete(recursive: true));

  Future<File> sample(String name, int size) async {
    final r = Random(7);
    final f = File('${root.path}/$name');
    await f.writeAsBytes(List.generate(size, (_) => r.nextInt(256)));
    return f;
  }

  test('dosya parçası ikili kodlanıp çözülür', () {
    final c = FileChunk(0xABCDEF01, Uint8List.fromList([1, 2, 3]));
    final d = Packet.decode(c.encode()) as FileChunk;
    expect(d.id, 0xABCDEF01);
    expect(d.data, [1, 2, 3]);
    expect(Packet.decode(const FileEnd(5).encode()), isA<FileEnd>());
  });

  test('dosya bozulmadan ve sırayla karşıya gider', () async {
    final pair = Pair(root);
    final big = await sample('büyük.bin', 700 * 1024 + 13);
    final small = await sample('küçük.txt', 10);
    final id1 = await pair.a.sendFile(big);
    final id2 = await pair.a.sendFile(small);

    final got1 = await settled(pair.b, 'i$id1');
    final got2 = await settled(pair.b, 'i$id2');
    expect(got1.status, TransferStatus.done);
    expect(await File(got1.location!).readAsBytes(), await big.readAsBytes());
    expect(got2.location, endsWith('küçük.txt'));
    expect((await settled(pair.a, 'o$id1')).status, TransferStatus.done);
    // Geride .part kalmaz.
    final left = Directory('${root.path}/b').listSync().map((e) => e.path);
    expect(left.where((p) => p.endsWith('.part')), isEmpty);
  });

  test('aynı ad tekrar gelirse numaralanır', () async {
    final pair = Pair(root);
    final f = await sample('rapor.pdf', 100);
    final id1 = await pair.a.sendFile(f);
    await settled(pair.b, 'i$id1');
    final id2 = await pair.a.sendFile(f);
    final t = await settled(pair.b, 'i$id2');
    expect(t.location, endsWith('rapor (1).pdf'));
  });

  test('alıcı durdurursa gönderen de durur, yarım dosya silinir', () async {
    final pair = Pair(root);
    var chunks = 0;
    pair.spy = (p) {
      if (p is FileChunk && ++chunks == 3) {
        final t = pair.b.transfers.first;
        scheduleMicrotask(() => pair.b.cancel(t));
      }
    };
    final id = await pair.a.sendFile(await sample('iptal.bin', 2 << 20));
    final out = await settled(pair.a, 'o$id');
    expect(out.status, TransferStatus.canceled);
    expect((await settled(pair.b, 'i$id')).status, TransferStatus.canceled);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(Directory('${root.path}/b').listSync(), isEmpty);
  });

  test('sınırdan büyük dosya reddedilir', () async {
    final pair = Pair(root, maxSize: 1000);
    final id = await pair.a.sendFile(await sample('dev.bin', 5000));
    final out = await settled(pair.a, 'o$id');
    expect(out.status, TransferStatus.canceled);
    expect(out.error, 'Dosya çok büyük.');
    // Gönderenin dosyayı bırakması için.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('bağlantı koparsa yarım kalanlar başarısız olur', () async {
    final pair = Pair(root);
    pair.spy = (p) {
      if (p is FileChunk) {
        pair.spy = null;
        scheduleMicrotask(() {
          pair.a.close();
          pair.b.close();
        });
      }
    };
    final id = await pair.a.sendFile(await sample('kopuk.bin', 1 << 20));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final out = pair.a.transfers.firstWhere((t) => t.key == 'o$id');
    expect(out.status, TransferStatus.failed);
    expect(Directory('${root.path}/b').listSync(), isEmpty);
  });

  test('dosya adı temizlenir', () {
    expect(safeFileName(r'..\..\Windows\evil.exe'), 'evil.exe');
    expect(safeFileName('a<b>:c?.txt'), 'a_b__c_.txt');
    expect(safeFileName('CON.txt'), '_CON.txt');
    expect(safeFileName('.bashrc'), 'dosya.bashrc');
    expect(safeFileName('ad. '), 'ad');
    expect(numberedName('foto.jpg', 2), 'foto (2).jpg');
    expect(fileSize(1536), '1.5 KB');
  });
}
