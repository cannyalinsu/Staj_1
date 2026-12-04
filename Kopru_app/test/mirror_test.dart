import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/domain/protocol/packet.dart';

T roundtrip<T extends Packet>(T p) => Packet.decode(p.encode()) as T;

void main() {
  test('bildirim paketi gidip gelir', () {
    final p = roundtrip(
      const NotificationPosted(
        key: '0|com.whatsapp|1',
        app: 'WhatsApp',
        package: 'com.whatsapp',
        title: 'Ayşe',
        text: 'Akşam geliyor musun?',
        at: 1700000000000,
        icon: 'iVBOR',
      ),
    );
    expect(p.app, 'WhatsApp');
    expect(p.text, 'Akşam geliyor musun?');
    expect(p.at, 1700000000000);
    expect(p.icon, 'iVBOR');
    expect(roundtrip(const NotificationDismiss('k')).key, 'k');
    expect(roundtrip(const NotificationRemoved('k')).key, 'k');
  });

  test('telefon medyası gidip gelir; boşsa çalan yok', () {
    final m = roundtrip(
      const PhoneMedia(app: 'Spotify', title: 'Şarkı', playing: true),
    );
    expect(m.title, 'Şarkı');
    expect(m.artist, isNull);
    expect(m.playing, isTrue);
    expect(roundtrip(const PhoneMedia()).title, isNull);
    expect(
      roundtrip(const PhoneMediaCommand(PhoneMediaCommand.next)).action,
      'next',
    );
  });
}
