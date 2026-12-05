import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/input/input_dispatcher.dart';
import 'package:kopru/data/input/input_sink.dart';
import 'package:kopru/data/screen/screen_share.dart';
import 'package:kopru/data/screen/screen_source.dart';
import 'package:kopru/domain/protocol/packet.dart';

class _Source implements ScreenSource {
  var calls = 0;
  var changing = true;
  final fresh = <bool>[];

  @override
  Future<ScreenCapture> capture({
    required int maxWidth,
    required int quality,
    bool fresh = false,
  }) async {
    calls++;
    this.fresh.add(fresh);
    final jpeg = changing || fresh ? Uint8List.fromList([calls]) : null;
    return ScreenCapture(1920, 1080, jpeg);
  }

  @override
  void dispose() {}
}

class _Sink extends NoopInputSink {
  final to = <(double, double)>[];
  @override
  void moveTo(double x, double y) => to.add((x, y));
}

void main() {
  test('ekran paketleri gidip gelir', () {
    final f = ScreenFrame(7, 2560, 1440, Uint8List.fromList([1, 2, 3]));
    final back = Packet.decode(f.encode()) as ScreenFrame;
    expect((back.seq, back.screenWidth, back.screenHeight), (7, 2560, 1440));
    expect(back.jpeg, [1, 2, 3]);

    final t = Packet.decode(const PointerTo(0.123456, 0.5).encode());
    expect(t, isA<PointerTo>().having((p) => p.x, 'x', closeTo(0.12346, 1e-9)));
    final s = Packet.decode(
      const ScreenStart(maxWidth: 1600, quality: 60).encode(),
    ) as ScreenStart;
    expect((s.maxWidth, s.quality), (1600, 60));
    expect(
      (Packet.decode(
        const ScreenStop(reason: 'x').encode(),
      ) as ScreenStop).reason,
      'x',
    );
    expect((Packet.decode(const ScreenAck(9).encode()) as ScreenAck).seq, 9);
  });

  test('mutlak imleç ekran dışına taşmaz', () {
    final sink = _Sink();
    final d = InputDispatcher(sink);
    d.handle(const PointerTo(0.25, 0.75));
    d.handle(const PointerTo(-3, 9));
    d.handle(const PointerTo(double.nan, 0.5));
    expect(sink.to, [(0.25, 0.75), (0.0, 1.0)]);
  });

  test('onay gelmeden en çok iki kare yollanır', () async {
    final source = _Source();
    final sent = <ScreenFrame>[];
    final share = ScreenShare(
      source: source,
      send: (p) async => sent.add(p as ScreenFrame),
      fps: 100,
    );
    share.start(maxWidth: 1280, quality: 60);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(sent.length, 2);
    expect(source.fresh.first, isTrue);

    share.ack(sent[0].seq);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(sent.length, 3);
    share.stop();
  });

  test('değişmeyen ekran yollanmaz', () async {
    final source = _Source()..changing = false;
    final sent = <Packet>[];
    final share = ScreenShare(
      source: source,
      send: (p) async => sent.add(p),
      fps: 100,
    );
    share.start(maxWidth: 1280, quality: 60);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    // İlk kare (fresh) gider, sonra ekran değişmedikçe hiçbiri.
    expect(sent.length, 1);
    expect(source.calls, greaterThan(3));
    share.stop();
  });

  test('kanal kapanınca akış durur', () async {
    final share = ScreenShare(
      source: _Source(),
      send: (_) async => throw StateError('Kanal kapalı'),
      fps: 100,
    );
    share.start(maxWidth: 1280, quality: 60);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(share.active, isFalse);
  });
}
