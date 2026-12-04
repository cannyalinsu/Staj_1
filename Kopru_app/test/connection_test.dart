import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/data/net/discovery.dart';
import 'package:kopru/data/net/host_server.dart';
import 'package:kopru/data/net/remote_client.dart';
import 'package:kopru/data/repositories/device_repository.dart';
import 'package:kopru/domain/models/pairing_invite.dart';
import 'package:kopru/domain/protocol/packet.dart';

void main() {
  late Directory dir;
  late Identity pc, phone;
  late DeviceRepository pcDevices;
  late HostServer server;
  var confirmAnswer = true;
  String? shownOnPc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kopru');
    pc = await Identity.generate('Masaüstü');
    phone = await Identity.generate('Telefon');
    pcDevices = DeviceRepository(File('${dir.path}/devices.json'));
    shownOnPc = null;
    confirmAnswer = true;
    server = HostServer(
      identity: pc,
      devices: pcDevices,
      port: 0,
      discoveryPort: 0,
      confirm: (name, code) async {
        shownOnPc = code;
        return confirmAnswer;
      },
    );
    await server.start();
  });

  tearDown(() async {
    await server.stop();
    // Windows'ta son yazılan dosya kısa süre kilitli kalabilir.
    for (var i = 0; i < 10; i++) {
      try {
        await dir.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });

  Future<PairingInvite> localInvite() async {
    final i = await server.invite();
    return PairingInvite(
      name: i.name,
      addresses: const ['127.0.0.1'],
      port: i.port,
      hostKey: i.hostKey,
      token: i.token,
    );
  }

  test('davet bağlantısı gidip gelir', () async {
    final i = await localInvite();
    final back = PairingInvite.parse(i.toUri())!;
    expect(back.name, 'Masaüstü');
    expect(back.addresses, ['127.0.0.1']);
    expect(back.hostKey, i.hostKey);
    expect(back.token, i.token);
    expect(PairingInvite.parse('https://example.com'), isNull);
  });

  test('QR ile eşleşir, iki taraf kaydeder, ping yanıtlanır', () async {
    final sessions = server.sessions.first;
    final s = await RemoteClient(phone).pairWithInvite(await localInvite());
    expect(s.host.id, pc.id);
    expect(s.host.name, 'Masaüstü');

    final hs = await sessions;
    expect(hs.device.id, phone.id);
    expect((await pcDevices.find(phone.id))?.name, 'Telefon');

    final pong = s.channel.packets.firstWhere((p) => p is Pong);
    await s.channel.send(const Ping(42));
    expect(((await pong) as Pong).at, 42);
    await s.channel.close();
  });

  test('QR anahtarı tek kullanımlık', () async {
    final invite = await localInvite();
    final first = await RemoteClient(phone).pairWithInvite(invite);
    await first.channel.close();
    final other = await Identity.generate('Başka');
    await expectLater(
      RemoteClient(other).pairWithInvite(invite),
      throwsA(isA<PairingFailure>()),
    );
  });

  test('davetteki anahtar uymazsa bağlanmaz', () async {
    final i = await localInvite();
    final fake = await Identity.generate('Sahte');
    final bad = PairingInvite(
      name: i.name,
      addresses: i.addresses,
      port: i.port,
      hostKey: fake.publicKey,
      token: i.token,
    );
    await expectLater(
      RemoteClient(phone).pairWithInvite(bad),
      throwsA(isA<PairingFailure>()),
    );
    expect(await pcDevices.all(), isEmpty);
  });

  test('elle kodla eşleşmede iki ekranın kodu aynı', () async {
    String? shownOnPhone;
    final saved = server.sessions.first;
    final s = await RemoteClient(phone).pairWithCode(
      address: '127.0.0.1',
      port: server.boundPort,
      code: server.secret.code,
      onVerify: (c) => shownOnPhone = c,
    );
    expect(shownOnPhone, isNotNull);
    expect(shownOnPhone, shownOnPc);
    await saved;
    await s.channel.close();
  });

  test('bilgisayar reddederse eşleşmez', () async {
    confirmAnswer = false;
    await expectLater(
      RemoteClient(phone).pairWithCode(
        address: '127.0.0.1',
        port: server.boundPort,
        code: server.secret.code,
        onVerify: (_) {},
      ),
      throwsA(isA<PairingFailure>()),
    );
    expect(await pcDevices.all(), isEmpty);
  });

  test('yanlış kod reddedilir', () async {
    final wrong = server.secret.code == '000000' ? '111111' : '000000';
    await expectLater(
      RemoteClient(phone).pairWithCode(
        address: '127.0.0.1',
        port: server.boundPort,
        code: wrong,
        onVerify: (_) {},
      ),
      throwsA(isA<PairingFailure>()),
    );
  });

  test(
    'eşleşmiş telefon kodsuz yeniden bağlanır, tanımayan bağlanamaz',
    () async {
      final first = await RemoteClient(phone)
          .pairWithInvite(await localInvite());
      await first.channel.close();

      final again = await RemoteClient(phone).reconnect(first.host);
      expect(again.host.id, pc.id);
      await again.channel.close();

      final stranger = await Identity.generate('Yabancı');
      await expectLater(
        RemoteClient(stranger).reconnect(first.host),
        throwsA(isA<PairingFailure>()),
      );
    },
  );

  test('ağda bulma bilgisayarı adıyla ve portuyla bulur', () async {
    final found = await Discovery(port: server.boundDiscoveryPort!)
        .scan(targets: [InternetAddress.loopbackIPv4]);
    expect(found, hasLength(1));
    expect(found.single.id, pc.id);
    expect(found.single.name, 'Masaüstü');
    expect(found.single.port, server.boundPort);
  });

  test('adres değişince yeniden bağlanma ağda arayıp bulur', () async {
    final first = await RemoteClient(phone).pairWithInvite(await localInvite());
    await first.channel.close();

    // Kayıtlı port artık boş: eski adres çalışmıyor.
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = probe.port;
    await probe.close();
    final stale = first.host.copyWith(port: deadPort);

    final client = RemoteClient(
      phone,
      discovery: Discovery(port: server.boundDiscoveryPort!),
    );
    final again = await client.reconnect(
      stale,
      scanTargets: [InternetAddress.loopbackIPv4],
    );
    expect(again.host.id, pc.id);
    expect(again.host.port, server.boundPort);
    await again.channel.close();
  });
}
