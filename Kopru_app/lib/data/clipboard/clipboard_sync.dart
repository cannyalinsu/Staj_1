import 'dart:async';

import '../../domain/protocol/packet.dart';
import 'system_clipboard.dart';

/// Bilgisayar panosunu izler, değişince metni yollar; telefondan gelen metni
/// panoya yazar. Kendi yazdığını geri yollamaz.
class ClipboardSync {
  ClipboardSync(
    this.board, {
    required this.send,
    this.onChange,
    this.interval = const Duration(milliseconds: 600),
  });

  final SystemClipboard board;
  final void Function(String text) send;

  /// Her eşitlenen metin; [incoming] telefondan geldiyse true.
  final void Function(String text, {required bool incoming})? onChange;
  final Duration interval;

  Timer? _timer;
  int _seq = 0;
  String? _last;
  var _busy = false;

  /// Bağlanınca çağrılır; o anki pano içeriği yollanmaz, yalnız değişiklikler.
  void start() {
    _seq = board.sequence;
    _timer = Timer.periodic(interval, (_) => poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Bir kez denetler (zamanlayıcı ve testler için).
  Future<void> poll() async {
    if (_busy) return;
    final seq = board.sequence;
    if (seq == _seq) return;
    _busy = true;
    _seq = seq;
    try {
      final text = await board.read();
      if (text == null || text.isEmpty || text == _last) return;
      if (text.length > ClipboardUpdate.maxLength) return;
      _last = text;
      send(text);
      onChange?.call(text, incoming: false);
    } finally {
      _busy = false;
    }
  }

  /// Telefondan gelen metni panoya yazar.
  Future<void> receive(String text) async {
    if (text.isEmpty || text.length > ClipboardUpdate.maxLength) return;
    _last = text;
    await board.write(text);
    // Kendi yazdığımız değişiklik geri yollanmasın.
    _seq = board.sequence;
    onChange?.call(text, incoming: true);
  }
}
