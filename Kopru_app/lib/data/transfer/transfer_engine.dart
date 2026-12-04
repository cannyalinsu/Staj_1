import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../domain/models/transfer.dart';
import '../../domain/protocol/packet.dart';
import 'file_store.dart';

/// Bir bağlantı boyunca dosya gönderir ve alır. Gönderilenler sırayla gider;
/// alıcı her parçayı onaylar, onaylanmamış parça sayısı [window]'u geçmez.
class TransferEngine {
  TransferEngine({
    required this.send,
    required this.store,
    this.maxSize = 4 << 30,
    this.window = 8,
  });

  final Future<void> Function(Packet p) send;
  final FileStore store;
  final int maxSize;
  final int window;

  static const _progressEvery = Duration(milliseconds: 120);

  final _changes = StreamController<Transfer>.broadcast(sync: true);
  final _all = <String, Transfer>{};
  final _queue = <(int, File)>[];
  final _incoming = <int, _Incoming>{};
  final _lastEmit = <String, DateTime>{};
  final _random = Random.secure();
  _Outgoing? _current;
  var _sending = false;
  var _closed = false;

  /// Her durum değişikliği (ilerleme saniyede birkaç kez).
  Stream<Transfer> get changes => _changes.stream;
  List<Transfer> get transfers => List.unmodifiable(_all.values);

  /// Dosyayı sıraya ekler; kimliğini döner.
  Future<int> sendFile(File file, {String? name}) async {
    final size = await file.length();
    final id = _random.nextInt(0xFFFFFFFF) + 1;
    _emit(
      Transfer(
        id: id,
        name: name ?? file.uri.pathSegments.last,
        size: size,
        outgoing: true,
      ),
    );
    _queue.add((id, file));
    unawaited(_pump());
    return id;
  }

  Future<void> _pump() async {
    if (_sending) return;
    _sending = true;
    try {
      while (_queue.isNotEmpty && !_closed) {
        final (id, file) = _queue.removeAt(0);
        if (_all['o$id']?.status != TransferStatus.waiting) continue;
        await _sendOne(id, file);
      }
    } finally {
      _sending = false;
    }
  }

  Future<void> _sendOne(int id, File file) async {
    final t = _all['o$id']!;
    final out = _current = _Outgoing(id);
    _emit(
      t.copyWith(status: TransferStatus.running, startedAt: DateTime.now()),
    );
    try {
      await send(FileOffer(id, name: t.name, size: t.size));
      await for (final chunk in file.openRead()) {
        await out.room(window);
        if (out.stopped) break;
        out.inFlight++;
        await send(
          FileChunk(id, chunk is Uint8List ? chunk : Uint8List.fromList(chunk)),
        );
      }
      if (out.stopped) return;
      await send(FileEnd(id));
      await out.finished.future;
    } on FileSystemException {
      _end('o$id', TransferStatus.failed, error: 'Dosya okunamadı.');
      await _tell(FileCancel(id, reason: 'Gönderen dosyayı okuyamadı.'));
    } on Object {
      _end('o$id', TransferStatus.failed, error: 'Bağlantı koptu.');
    } finally {
      _current = null;
    }
  }

  /// Bu aktarımla ilgili paketse işler ve true döner.
  bool handle(Packet p) {
    switch (p) {
      case FileOffer():
        _onOffer(p);
      case FileChunk():
        _onChunk(p);
      case FileEnd():
        _onEnd(p);
      case FileAck():
        _onAck(p);
      case FileCancel():
        _onCancel(p);
      default:
        return false;
    }
    return true;
  }

  // Gönderen taraf.

  void _onAck(FileAck a) {
    final out = _current;
    if (out == null || out.id != a.id) return;
    final key = 'o${a.id}';
    final t = _all[key];
    if (t == null) return;
    if (a.done) {
      _end(key, TransferStatus.done, bytes: t.size);
      out.finish();
      return;
    }
    out.inFlight--;
    out.wake();
    _progress(key, a.bytes);
  }

  // Alan taraf.

  void _onOffer(FileOffer o) {
    final key = 'i${o.id}';
    if (_all.containsKey(key)) return;
    final now = DateTime.now();
    _emit(
      Transfer(
        id: o.id,
        name: o.name,
        size: o.size,
        outgoing: false,
        status: TransferStatus.running,
        startedAt: now,
      ),
    );
    if (o.size < 0 || o.size > maxSize) {
      _end(key, TransferStatus.failed, error: 'Dosya çok büyük.');
      _tell(FileCancel(o.id, reason: 'Dosya çok büyük.'));
      return;
    }
    final inc = _incoming[o.id] = _Incoming(o.id, o.size)
      ..onError = _failIncoming;
    inc.then(() async => inc.file = await store.create(o.name, o.size));
  }

  void _onChunk(FileChunk c) {
    final inc = _incoming[c.id];
    if (inc == null) return;
    inc.then(() async {
      inc.bytes += c.data.length;
      if (inc.bytes > inc.size) throw const FormatException('Fazla veri');
      await inc.file!.write(c.data);
      await _tell(FileAck(c.id, bytes: inc.bytes));
      _progress('i${c.id}', inc.bytes);
    });
  }

  void _onEnd(FileEnd e) {
    final inc = _incoming[e.id];
    if (inc == null) return;
    inc.then(() async {
      if (inc.bytes != inc.size) throw const FormatException('Eksik veri');
      final where = await inc.file!.finish();
      _incoming.remove(e.id);
      _end('i${e.id}', TransferStatus.done, location: where);
      await _tell(FileAck(e.id, bytes: inc.bytes, done: true));
    });
  }

  void _onCancel(FileCancel c) {
    final why = c.reason ?? 'Karşı taraf durdurdu.';
    final out = _current;
    if (out != null && out.id == c.id) {
      out.stop();
      _end('o${c.id}', TransferStatus.canceled, error: why);
    }
    if (_all['o${c.id}']?.status == TransferStatus.waiting) {
      _end('o${c.id}', TransferStatus.canceled, error: why);
    }
    final inc = _incoming.remove(c.id);
    if (inc != null) {
      inc.kill();
      _end('i${c.id}', TransferStatus.canceled, error: why);
    }
  }

  /// Kullanıcı durdurdu.
  void cancel(Transfer t) {
    if (!t.active) return;
    _end(t.key, TransferStatus.canceled, error: 'Durduruldu.');
    if (t.outgoing) {
      final out = _current;
      if (out != null && out.id == t.id) out.stop();
      if (t.status == TransferStatus.running) _tell(FileCancel(t.id));
    } else {
      _incoming.remove(t.id)?.kill();
      _tell(FileCancel(t.id));
    }
  }

  /// Bağlantı kapandı: süren her şey yarım kalır.
  void close() {
    if (_closed) return;
    _closed = true;
    _current?.stop();
    for (final inc in _incoming.values) {
      inc.kill();
    }
    _incoming.clear();
    for (final t in _all.values.toList()) {
      if (t.active) {
        _end(t.key, TransferStatus.failed, error: 'Bağlantı koptu.');
      }
    }
    _changes.close();
  }

  // Ortak.

  Future<void> _tell(Packet p) => send(p).catchError((_) {});

  void _emit(Transfer t) {
    _all[t.key] = t;
    if (!_changes.isClosed) _changes.add(t);
  }

  void _progress(String key, int bytes) {
    final t = _all[key];
    if (t == null || t.status != TransferStatus.running) return;
    final now = DateTime.now();
    final last = _lastEmit[key];
    if (last != null && now.difference(last) < _progressEvery) {
      _all[key] = t.copyWith(bytes: bytes);
      return;
    }
    _lastEmit[key] = now;
    _emit(t.copyWith(bytes: bytes));
  }

  void _end(
    String key,
    TransferStatus status, {
    int? bytes,
    String? location,
    String? error,
  }) {
    final t = _all[key];
    if (t == null || !t.active) return;
    _lastEmit.remove(key);
    _emit(
      t.copyWith(
        status: status,
        bytes: bytes,
        endedAt: DateTime.now(),
        location: location,
        error: error,
      ),
    );
  }

  /// Alırken bir adım hata verirse aktarım durur, yarım dosya silinir.
  void _failIncoming(_Incoming inc) {
    if (_incoming.remove(inc.id) == null) return;
    inc.kill();
    _end('i${inc.id}', TransferStatus.failed, error: 'Dosya yazılamadı.');
    _tell(FileCancel(inc.id, reason: 'Alıcı dosyayı yazamadı.'));
  }
}

class _Outgoing {
  _Outgoing(this.id);
  final int id;
  var inFlight = 0;
  var stopped = false;
  final finished = Completer<void>();
  Completer<void>? _waiter;

  /// Pencerede yer açılana ya da durdurulana kadar bekler.
  Future<void> room(int window) async {
    while (inFlight >= window && !stopped) {
      await (_waiter = Completer<void>()).future;
    }
  }

  void wake() {
    final w = _waiter;
    _waiter = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  void stop() {
    stopped = true;
    wake();
    finish();
  }

  void finish() {
    if (!finished.isCompleted) finished.complete();
  }
}

/// Gelen dosyanın işleri sırayla yürür (aç, yaz, yaz, ..., bitir).
class _Incoming {
  _Incoming(this.id, this.size);
  final int id;
  final int size;
  IncomingFile? file;
  var bytes = 0;
  var dead = false;
  Future<void> _tail = Future.value();
  void Function(_Incoming)? onError;

  void then(Future<void> Function() step) {
    _tail = _tail.then((_) async {
      if (dead) return;
      try {
        await step();
      } on Object {
        onError?.call(this);
      }
    });
  }

  void kill() {
    if (dead) return;
    dead = true;
    _tail = _tail.then((_) => file?.abort());
  }
}
