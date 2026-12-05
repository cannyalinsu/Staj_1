import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/input/input_dispatcher.dart';
import 'package:kopru/data/input/input_sink.dart';
import 'package:kopru/domain/protocol/packet.dart';
import 'package:kopru/domain/text_delta.dart';
import 'package:kopru/ui/features/control/touchpad_gestures.dart';

class _Sink implements InputSink {
  final log = <String>[];
  @override
  void move(int dx, int dy) => log.add('move $dx,$dy');
  @override
  void moveTo(double x, double y) => log.add('to $x,$y');
  @override
  void button(MouseButton b, {required bool down}) =>
      log.add('${b.name} ${down ? 'down' : 'up'}');
  @override
  void click(MouseButton b, int count) => log.add('click ${b.name} x$count');
  @override
  void wheel(int v, int h) => log.add('wheel $v,$h');
  @override
  void type(String text) => log.add('type $text');
  @override
  void press(String key, Set<Modifier> mods) =>
      log.add('press ${[...mods.map((m) => m.name), key].join('+')}');
}

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  group('paketler', () {
    test('giriş paketleri gidip gelir', () {
      final packets = <Packet>[
        const PointerMove(1.234, -5),
        const ButtonState(MouseButton.right, down: true),
        const Click(MouseButton.middle, count: 2),
        const Scroll(0, 12.5),
        const TypeText('çğış İ'),
        const KeyPress('c', mods: {Modifier.ctrl, Modifier.shift}),
      ];
      for (final p in packets) {
        final back = Packet.fromJson(p.toJson());
        expect(back.runtimeType, p.runtimeType);
        expect(back.toJson(), p.toJson());
      }
    });
  });

  group('dağıtıcı', () {
    late _Sink sink;
    late InputDispatcher d;
    setUp(() {
      sink = _Sink();
      d = InputDispatcher(sink);
    });

    test('kesirli hareket birikir', () {
      d.handle(const PointerMove(0.4, 0));
      d.handle(const PointerMove(0.4, 0));
      expect(sink.log, isEmpty);
      d.handle(const PointerMove(0.4, -1.5));
      expect(sink.log, ['move 1,-1']);
    });

    test('kaydırma tekerlek birimine çevrilir, aşağı negatif', () {
      d.handle(const Scroll(0, 30));
      expect(sink.log, ['wheel -120,0']);
    });

    test('geçersiz tuş ve giriş olmayan paket yok sayılır', () {
      expect(d.handle(const KeyPress('rm -rf')), isTrue);
      expect(d.handle(const Ping(1)), isFalse);
      d.handle(const KeyPress(Keys.enter, mods: {Modifier.alt}));
      expect(sink.log, ['press alt+enter']);
    });
  });

  group('touchpad', () {
    late List<String> log;
    late TouchpadGestures g;
    setUp(() {
      log = [];
      g = TouchpadGestures(
        onMove: (x, y) => log.add('move $x,$y'),
        onScroll: (x, y) => log.add('scroll $x,$y'),
        onClick: (b) => log.add('click ${b.name}'),
        onButton: (b, down) => log.add('${b.name} ${down ? 'down' : 'up'}'),
      );
    });

    test('dokunuş sol tık', () {
      g.down(1, const Offset(10, 10), ms(0));
      g.up(1, ms(80));
      expect(log, ['click left']);
    });

    test('kaydırma imleci taşır, tık yok', () {
      g.down(1, const Offset(10, 10), ms(0));
      g.move(1, const Offset(30, 10));
      g.up(1, ms(100));
      expect(log, ['move 20.0,0.0']);
    });

    test('uzun basış tık sayılmaz', () {
      g.down(1, const Offset(10, 10), ms(0));
      g.up(1, ms(600));
      expect(log, isEmpty);
    });

    test('iki parmak dokunuş sağ tık', () {
      g.down(1, const Offset(10, 10), ms(0));
      g.down(2, const Offset(60, 10), ms(10));
      g.up(1, ms(90));
      g.up(2, ms(100));
      expect(log, ['click right']);
    });

    test('iki parmak kaydırma tekerlek, imleç oynamaz', () {
      g.down(1, const Offset(10, 10), ms(0));
      g.down(2, const Offset(60, 10), ms(5));
      g.move(1, const Offset(10, 40));
      g.move(2, const Offset(60, 40));
      g.up(1, ms(300));
      g.move(2, const Offset(60, 80));
      g.up(2, ms(320));
      expect(log, ['scroll 0.0,15.0', 'scroll 0.0,15.0']);
    });

    test('dokun + basılı tut kaydır sürükler', () {
      g.down(1, const Offset(10, 10), ms(0));
      g.up(1, ms(60));
      g.down(1, const Offset(12, 10), ms(150));
      g.move(1, const Offset(40, 10));
      g.up(1, ms(500));
      expect(log, ['click left', 'left down', 'move 28.0,0.0', 'left up']);
    });
  });

  group('metin farkı', () {
    test('ekleme', () {
      final t = TextDelta.between('mer', 'merhaba');
      expect((t.deletions, t.insert), (0, 'haba'));
    });
    test('silme', () {
      final t = TextDelta.between('merhaba', 'merh');
      expect((t.deletions, t.insert), (3, ''));
    });
    test('otomatik düzeltme kelimeyi değiştirir', () {
      final t = TextDelta.between('selam dunya', 'selam dünya');
      expect((t.deletions, t.insert), (4, 'ünya'));
    });
  });
}
