import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'screen_source.dart';

typedef _CaptureC = Int32 Function(
  Int32 maxWidth,
  Int32 quality,
  Uint32 lastHash,
  Pointer<Pointer<Uint8>> out,
  Pointer<Int32> outLen,
  Pointer<Int32> screenW,
  Pointer<Int32> screenH,
  Pointer<Uint32> hash,
);
typedef _CaptureDart = int Function(
  int maxWidth,
  int quality,
  int lastHash,
  Pointer<Pointer<Uint8>> out,
  Pointer<Int32> outLen,
  Pointer<Int32> screenW,
  Pointer<Int32> screenH,
  Pointer<Uint32> hash,
);

/// Runner'daki KopruScreenCapture (windows/runner/screen_capture.cpp).
/// Yakalama ve JPEG kodlama ayrı bir isolate'ta: arayüz takılmaz.
class WindowsScreenSource implements ScreenSource {
  SendPort? _worker;
  Isolate? _isolate;
  Future<SendPort>? _starting;

  Future<SendPort> _ensure() {
    final w = _worker;
    if (w != null) return Future.value(w);
    return _starting ??= () async {
      final ready = ReceivePort();
      _isolate = await Isolate.spawn(_main, ready.sendPort);
      final port = await ready.first as SendPort;
      return _worker = port;
    }();
  }

  @override
  Future<ScreenCapture> capture({
    required int maxWidth,
    required int quality,
    bool fresh = false,
  }) async {
    final worker = await _ensure();
    final reply = ReceivePort();
    worker.send((reply.sendPort, maxWidth, quality, fresh));
    final r = await reply.first;
    if (r is! (int, int, TransferableTypedData?)) {
      throw StateError('Ekran yakalanamadı');
    }
    final (w, h, data) = r;
    return ScreenCapture(w, h, data?.materialize().asUint8List());
  }

  @override
  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _worker = null;
    _starting = null;
  }

  static void _main(SendPort ready) {
    final lib = DynamicLibrary.executable();
    final capture = lib.lookupFunction<_CaptureC, _CaptureDart>(
      'KopruScreenCapture',
    );
    final free = lib
        .lookupFunction<
          Void Function(Pointer<Uint8>),
          void Function(Pointer<Uint8>)
        >('KopruScreenFree');
    var last = 0;
    final inbox = ReceivePort();
    ready.send(inbox.sendPort);
    inbox.listen((msg) {
      final (SendPort reply, int maxWidth, int quality, bool fresh) =
          msg as (SendPort, int, int, bool);
      final out = calloc<Pointer<Uint8>>();
      final len = calloc<Int32>();
      final sw = calloc<Int32>();
      final sh = calloc<Int32>();
      final hash = calloc<Uint32>();
      try {
        final rc = capture(
          maxWidth,
          quality,
          fresh ? 0 : last,
          out,
          len,
          sw,
          sh,
          hash,
        );
        if (rc != 0) {
          reply.send(null);
          return;
        }
        last = hash.value;
        TransferableTypedData? data;
        if (out.value != nullptr) {
          data = TransferableTypedData.fromList([
            Uint8List.fromList(out.value.asTypedList(len.value)),
          ]);
          free(out.value);
        }
        reply.send((sw.value, sh.value, data));
      } finally {
        calloc
          ..free(out)
          ..free(len)
          ..free(sw)
          ..free(sh)
          ..free(hash);
      }
    });
  }
}
