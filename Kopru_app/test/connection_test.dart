import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/data/net/discovery.dart';
import 'package:kopru/data/net/host_server.dart';
import 'package:kopru/data/net/remote_client.dart';
import 'package:kopru/data/net/secure_channel.dart';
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
    server.openPairing();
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
    expect(await found.single.isHost(pc.publicKey), isTrue);
    expect(await found.single.isHost(phone.publicKey), isFalse);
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

  test('eşleşme kapalıyken ağda bulma adı söylemez', () async {
    server.closePairing();
    final found = await Discovery(port: server.boundDiscoveryPort!)
        .scan(targets: [InternetAddress.loopbackIPv4]);
    expect(found, hasLength(1));
    expect(found.single.name, isNull);
    expect(await found.single.isHost(pc.publicKey), isTrue);
  });

  test('ağda bulma kısa sorulara yanıt vermez (yansıtma yok)', () async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    var replies = 0;
    socket.listen((e) {
      if (e == RawSocketEvent.read && socket.receive() != null) replies++;
    });
    socket.send(
      'KOPRU2?'.codeUnits,
      InternetAddress.loopbackIPv4,
      server.boundDiscoveryPort!,
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    socket.close();
    expect(replies, 0);
  });

  test('QR ile eşleşme de bilgisayarda onay ister', () async {
    confirmAnswer = false;
    await expectLater(
      RemoteClient(phone).pairWithInvite(await localInvite()),
      throwsA(isA<PairingFailure>()),
    );
    expect(await pcDevices.all(), isEmpty);
  });

  test('eşleşme penceresi kapalıyken QR ve kod geçmez', () async {
    final invite = await localInvite();
    final code = server.secret.code;
    server.closePairing();
    await expectLater(
      RemoteClient(phone).pairWithInvite(invite),
      throwsA(isA<PairingFailure>()),
    );
    await expectLater(
      RemoteClient(phone).pairWithCode(
        address: '127.0.0.1',
        port: server.boundPort,
        code: code,
        onVerify: (_) {},
      ),
      throwsA(isA<PairingFailure>()),
    );
    expect(shownOnPc, isNull);
  });

  test('5 yanlış koddan sonra doğru kod da geçmez', () async {
    final right = server.secret.code;
    final wrong = right == '000000' ? '111111' : '000000';
    for (var i = 0; i < HostServer.maxWrong; i++) {
      await expectLater(
        RemoteClient(phone).pairWithCode(
          address: '127.0.0.1',
          port: server.boundPort,
          code: wrong,
          onVerify: (_) {},
        ),
        throwsA(isA<PairingFailure>()),
      );
    }
    expect(server.pairingOpen, isFalse);
    await expectLater(
      RemoteClient(phone).pairWithCode(
        address: '127.0.0.1',
        port: server.boundPort,
        code: right,
        onVerify: (_) {},
      ),
      throwsA(isA<PairingFailure>()),
    );
  });

  test('tarayıcıdan (Origin başlığıyla) bağlantı reddedilir', () async {
    await expectLater(
      WebSocket.connect(
        'ws://127.0.0.1:${server.boundPort}/kopru',
        headers: {'Origin': 'https://kotu.example'},
      ),
      throwsA(isA<WebSocketException>()),
    );
  });

  test('taahhüdü tutmayan el sıkışma kapatılır', () async {
    final ws = await WebSocket.connect('ws://127.0.0.1:${server.boundPort}');
    final it = StreamIterator<dynamic>(ws);
    final key = base64Encode(List.filled(32, 9));
    ws.add(
      jsonEncode({
        't': 'hello',
        'v': SecureChannel.version,
        'c': base64Encode(List.filled(32, 1)),
      }),
    );
    expect(await it.moveNext(), isTrue);
    ws.add(jsonEncode({'t': 'reveal', 'name': 'x', 's': key, 'e': key}));
    // Bilgisayar bağlantıyı kapatır; başka mesaj gelmez.
    expect(await it.moveNext().timeout(const Duration(seconds: 5)), isFalse);
  });
}
