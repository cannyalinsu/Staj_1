import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/clipboard/clipboard_sync.dart';
import 'package:kopru/data/clipboard/system_clipboard.dart';
import 'package:kopru/domain/protocol/packet.dart';

/// Bellekte pano: her yazışta sıra numarası artar (Windows gibi).
class FakeClipboard implements SystemClipboard {
  String? text;
  int _seq = 1;

  /// Kullanıcının bilgisayarda kopyalaması.
  void copy(String t) {
    text = t;
    _seq++;
  }

  @override
  int get sequence => _seq;
  @override
  Future<String?> read() async => text;
  @override
  Future<void> write(String t) async => copy(t);
}

void main() {
  test('pano paketi gidip gelir', () {
    final p = Packet.fromJson(const ClipboardUpdate('merhaba\nçğüş').toJson());
    expect(p, isA<ClipboardUpdate>());
    expect((p as ClipboardUpdate).text, 'merhaba\nçğüş');
  });

  group('ClipboardSync', () {
    late FakeClipboard board;
    late List<String> sent;
    late ClipboardSync sync;

    setUp(() {
      board = FakeClipboard()..copy('bağlanmadan önce');
      sent = [];
      sync = ClipboardSync(board, send: sent.add)..start();
    });
    tearDown(() => sync.stop());

    test('bağlanırken var olan içerik gitmez, değişiklik gider', () async {
      await sync.poll();
      expect(sent, isEmpty);
      board.copy('yeni');
      await sync.poll();
      await sync.poll();
      expect(sent, ['yeni']);
    });

    test('telefondan gelen yazılır ve geri yollanmaz', () async {
      await sync.receive('telefondan');
      expect(board.text, 'telefondan');
      await sync.poll();
      expect(sent, isEmpty);
    });

    test('aynı metin tekrar kopyalanırsa yeniden yollanmaz', () async {
      await sync.receive('aynı');
      board.copy('aynı');
      await sync.poll();
      expect(sent, isEmpty);
    });

    test('boş ve çok uzun metin yollanmaz', () async {
      board.copy('');
      await sync.poll();
      board.copy('x' * (ClipboardUpdate.maxLength + 1));
      await sync.poll();
      expect(sent, isEmpty);
    });
  });
}
