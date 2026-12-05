import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/data/net/discovery.dart';
import 'package:kopru/data/net/host_server.dart';
import 'package:kopru/data/net/relay.dart';
import 'package:kopru/data/net/remote_client.dart';
import 'package:kopru/data/repositories/device_repository.dart';
import 'package:kopru/domain/models/paired_device.dart';
import 'package:kopru/domain/protocol/packet.dart';

/// relay/src/index.js ile aynı kurallar: odada bir host bir phone, ikisi
/// gelince "relay:ready", biri ayrılınca öteki de kapanır.
class FakeRelay {
  late HttpServer _server;
  final _rooms = <String, Map<String, WebSocket>>{};
  var joins = 0;

  Relay get relay => Relay(Uri.parse('ws://127.0.0.1:${_server.port}'));

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((req) async {
      final m = RegExp(r'^/v1/([0-9a-f]{64})$').firstMatch(req.uri.path);
      final role = req.uri.queryParameters['role'];
      if (m == null || (role != 'host' && role != 'phone')) {
        req.response.statusCode = 404;
        return req.response.close();
      }
      joins++;
      final ws = await WebSocketTransformer.upgrade(req);
      final room = _rooms.putIfAbsent(m[1]!, () => {});
      final other = role == 'host' ? 'phone' : 'host';
      final old = room.remove(role);
      if (old != null) {
        await old.close(4000);
        await room.remove(other)?.close(4001);
      }
      room[role!] = ws;
      if (room.containsKey(other)) {
        for (final s in room.values) {
          s.add('relay:ready');
        }
      }
      ws.listen(
        (data) => room[other]?.add(data),
        onDone: () {
          if (room[role] != ws) return;
          room.remove(role);
          room.remove(other)?.close(4001);
        },
      );
    });
  }

  Future<void> stop() => _server.close(force: true);
}

void main() {
  late Directory dir;
  late Identity pc, phone;
  late DeviceRepository pcDevices;
  late HostServer server;
  late FakeRelay relay;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kopru_relay');
    pc = await Identity.generate('Masaüstü');
    phone = await Identity.generate('Telefon');
    pcDevices = DeviceRepository(File('${dir.path}/devices.json'));
    server = HostServer(
      identity: pc,
      devices: pcDevices,
      port: 0,
      discoveryPort: null,
      confirm: (_, _) async => true,
    );
    await server.start();
    relay = FakeRelay();
    await relay.start();
  });

  tearDown(() async {
    server.stopRelay();
    await server.stop();
    await relay.stop();
    for (var i = 0; i < 10; i++) {
      try {
        await dir.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });

  /// Bilgisayarın tanıdığı telefon; telefonun bildiği ulaşılamaz adres.
  Future<PairedDevice> pairOffline() async {
    await pcDevices.save(
      PairedDevice(
        id: phone.id,
        name: phone.name,
        publicKey: phone.publicKey,
        lastSeen: DateTime.now(),
      ),
    );
    return PairedDevice(
      id: pc.id,
      name: pc.name,
      publicKey: pc.publicKey,
      lastSeen: DateTime.now(),
      addresses: const ['127.0.0.1'],
      port: 1, // kapalı port: aynı ağda değilmiş gibi
    );
  }

  RemoteClient client(
    Identity me, {
    Duration wait = const Duration(seconds: 3),
  }) => RemoteClient(
    me,
    relay: relay.relay,
    relayWait: wait,
    discovery: const _NoDiscovery(),
  );

  test('oda iki tarafta aynı, başka çiftte farklı', () async {
    final a = await Relay.room(pc, phone.publicKey);
    expect(await Relay.room(phone, pc.publicKey), a);
    expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
    final other = await Identity.generate('Başka');
    expect(await Relay.room(other, pc.publicKey), isNot(a));
  });

  test('aynı ağda değilken aracı üstünden bağlanır', () async {
    final host = await pairOffline();
    await server.startRelay(relay.relay);
    final onPc = server.sessions.first;
    final s = await client(phone).reconnect(host, scanTargets: const []);
    expect(s.viaRelay, isTrue);
    expect(s.host.addresses, host.addresses);
    final pcSide = await onPc;
    expect(pcSide.device.id, phone.id);

    final pong = s.channel.packets.firstWhere((p) => p is Pong);
    await s.channel.send(const Ping(7));
    expect((await pong as Pong).at, 7);

    // Telefon ayrılınca bilgisayar odada yeniden bekler.
    await s.channel.close();
    await pcSide.channel.done;
    final again = await client(phone).reconnect(host, scanTargets: const []);
    expect(again.viaRelay, isTrue);
    await again.channel.close();
  });

  test('uzaktan erişim kapalıysa telefon bekleyip vazgeçer', () async {
    final host = await pairOffline();
    final c = client(phone, wait: const Duration(milliseconds: 500));
    await expectLater(
      c.reconnect(host, scanTargets: const []),
      throwsA(
        isA<PairingFailure>().having((e) => e.retryable, 'retryable', true),
      ),
    );
  });

  test('eşleşmemiş telefon aracıdan giremez', () async {
    await pairOffline();
    await server.startRelay(relay.relay);
    final stranger = await Identity.generate('Yabancı');
    final fakeHost = PairedDevice(
      id: pc.id,
      name: pc.name,
      publicKey: pc.publicKey,
      lastSeen: DateTime.now(),
      addresses: const ['127.0.0.1'],
      port: 1,
    );
    // Bilgisayar yalnız eşleşmiş cihazların odasında bekler.
    await expectLater(
      client(
        stranger,
        wait: const Duration(milliseconds: 800),
      ).reconnect(fakeHost, scanTargets: const []),
      throwsA(isA<PairingFailure>()),
    );
  });

  test('uzaktan erişim kapatılınca süren oturum düşer', () async {
    final host = await pairOffline();
    await server.startRelay(relay.relay);
    final s = await client(phone).reconnect(host, scanTargets: const []);
    server.stopRelay();
    await s.channel.done.timeout(const Duration(seconds: 3));
  });

  test('silinen cihazın odası kapanır', () async {
    final host = await pairOffline();
    await server.startRelay(relay.relay);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await pcDevices.remove(phone.id);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await expectLater(
      client(
        phone,
        wait: const Duration(milliseconds: 500),
      ).reconnect(host, scanTargets: const []),
      throwsA(isA<PairingFailure>()),
    );
  });

  // Gerçek Worker'a karşı: KOPRU_RELAY=ws://127.0.0.1:8787 flutter test ...
  final real = Platform.environment['KOPRU_RELAY'];
  test('gerçek aracı sunucu', skip: real == null, () async {
    final host = await pairOffline();
    final r = Relay(Uri.parse(real!));
    await server.startRelay(r);
    final s = await RemoteClient(
      phone,
      relay: r,
      discovery: const _NoDiscovery(),
    ).reconnect(host, scanTargets: const []);
    expect(s.viaRelay, isTrue);
    final pong = s.channel.packets.firstWhere((p) => p is Pong);
    final sw = Stopwatch()..start();
    await s.channel.send(const Ping(1));
    await pong;
    // ignore: avoid_print
    print('aracı gidiş-dönüş: ${sw.elapsedMilliseconds} ms');
    await s.channel.close();
    // Oda yenilenir: telefon yeniden girebilir.
    final again = await RemoteClient(
      phone,
      relay: r,
      discovery: const _NoDiscovery(),
    ).reconnect(host, scanTargets: const []);
    expect(again.viaRelay, isTrue);
    await again.channel.close();
  });

  // Küçük sınırlarla çalışan yerel Worker'lar (wrangler dev --var
  // TEST_LIMITS:...): kota ve hız sınırı istemciye doğru ulaşır mı?
  final quotaRelay = Platform.environment['KOPRU_RELAY_QUOTA'];
  test(
    'günlük kota dolunca oturum kapanır, yeniden giriş reddedilir',
    skip: quotaRelay == null,
    () async {
      final host = await pairOffline();
      final r = Relay(Uri.parse(quotaRelay!));
      await server.startRelay(r);
      final c = RemoteClient(phone, relay: r, discovery: const _NoDiscovery());
      final s = await c.reconnect(host, scanTargets: const []);
      // Her ping + pong iki mesaj; sınır 60.
      for (var i = 0; i < 40 && !s.channel.isClosed; i++) {
        await s.channel.send(Ping(i)).catchError((_) {});
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      await s.channel.done.timeout(const Duration(seconds: 5));
      await expectLater(
        c.reconnect(host, scanTargets: const []),
        throwsA(
          isA<PairingFailure>()
              .having((e) => e.retryable, 'retryable', false)
              .having((e) => e.message, 'message', contains('günlük sınır')),
        ),
      );
    },
  );

  final floodRelay = Platform.environment['KOPRU_RELAY_FLOOD'];
  test(
    'saniyede çok mesaj yollayan bağlantı kapanır',
    skip: floodRelay == null,
    () async {
      final host = await pairOffline();
      final r = Relay(Uri.parse(floodRelay!));
      await server.startRelay(r);
      final s = await RemoteClient(
        phone,
        relay: r,
        discovery: const _NoDiscovery(),
      ).reconnect(host, scanTargets: const []);
      for (var i = 0; i < 100; i++) {
        s.channel.send(Ping(i)).ignore();
      }
      await s.channel.done.timeout(const Duration(seconds: 5));
    },
  );
}

class _NoDiscovery extends Discovery {
  const _NoDiscovery();
  @override
  Future<List<FoundHost>> scan({
    Duration timeout = Duration.zero,
    List<InternetAddress>? targets,
  }) async => const [];
}
