import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/net/remote_client.dart';
import '../../../../data/services/link_keeper.dart';
import '../../../../domain/models/paired_device.dart';
import '../../../../domain/models/pairing_invite.dart';
import '../../../../domain/protocol/packet.dart';
import '../../../core/providers.dart';

enum LinkPhase { idle, connecting, verifying, connected, reconnecting, failed }

class RemoteState {
  const RemoteState({
    this.hosts = const [],
    this.phase = LinkPhase.idle,
    this.target,
    this.verification,
    this.error,
    this.rtts = const [],
    this.since,
    this.justPaired = false,
    this.viaRelay = false,
  });

  /// Eşleşmiş bilgisayarlar, en son görülen başta.
  final List<PairedDevice> hosts;
  final LinkPhase phase;

  /// Bağlanılan / bağlanılmaya çalışılan bilgisayar (QR'dan gelen yeni
  /// eşleşmede yalnız adı bilinir).
  final PairedDevice? target;

  /// Elle eşleşmede iki ekranda karşılaştırılan kod.
  final String? verification;
  final String? error;

  /// Son ping'lerin gidiş-dönüş süreleri (ms); null = yanıt gelmedi.
  final List<int?> rtts;
  final DateTime? since;

  /// Yeni eşleşme kutlama ekranı gösterilsin mi?
  final bool justPaired;

  /// Aynı ağda değil, internetteki aracı sunucu üstünden bağlı.
  final bool viaRelay;

  int? get latency {
    for (final r in rtts.reversed) {
      if (r != null) return r;
    }
    return null;
  }

  /// Yanıtlanan ping oranı (0..1).
  double get stability =>
      rtts.isEmpty ? 1 : rtts.where((r) => r != null).length / rtts.length;

  bool get busy =>
      phase == LinkPhase.connecting ||
      phase == LinkPhase.verifying ||
      phase == LinkPhase.reconnecting;

  RemoteState copyWith({
    List<PairedDevice>? hosts,
    LinkPhase? phase,
    PairedDevice? target,
    String? verification,
    String? error,
    List<int?>? rtts,
    DateTime? since,
    bool? justPaired,
    bool? viaRelay,
    bool clearError = false,
    bool clearVerification = false,
  }) => RemoteState(
    hosts: hosts ?? this.hosts,
    phase: phase ?? this.phase,
    target: target ?? this.target,
    verification: clearVerification ? null : verification ?? this.verification,
    error: clearError ? null : error ?? this.error,
    rtts: rtts ?? this.rtts,
    since: since ?? this.since,
    justPaired: justPaired ?? this.justPaired,
    viaRelay: viaRelay ?? this.viaRelay,
  );
}

class RemoteViewModel extends Notifier<RemoteState> {
  static const _pingEvery = Duration(seconds: 2);
  static const _pingLost = Duration(seconds: 4);

  /// Aracıda her ileti sunucu kotasından yer: ping seyrek, internet
  /// gecikmesi için bekleme uzun.
  static const _relayPingEvery = Duration(seconds: 10);
  static const _relayPingLost = Duration(seconds: 10);

  /// Bu kadar süre bağlanamazsa vazgeçilir (pil ve sunucu kotası).
  static const _giveUpAfter = Duration(minutes: 10);
  DateTime? _retrySince;
  static const _window = 20;

  late RemoteClient _client;
  RemoteSession? _session;
  StreamSubscription<Packet>? _sub;
  Timer? _pinger;
  final _pending = <int, DateTime>{};
  final _incoming = StreamController<Packet>.broadcast();

  /// Bilgisayardan gelen, ölçüm dışındaki paketler (ör. pano).
  Stream<Packet> get incoming => _incoming.stream;

  /// Kullanıcının bağlı kalmak istediği bilgisayar; null ise koptuğunda
  /// yeniden denenmez.
  String? _wanted;
  var _disposed = false;

  /// Her bağlanma denemesi numara alır; iptal edilen ya da yerine yenisi
  /// başlayan denemenin sonucu atılır.
  var _attempt = 0;

  @override
  RemoteState build() {
    _client = RemoteClient(
      ref.read(identityProvider),
      relay: ref.read(relayProvider),
    );
    final keeper = LinkKeeper(onDisconnect: disconnect);
    listenSelf((_, s) => _keep(keeper, s));
    ref.onDispose(() {
      keeper.dispose();
      _disposed = true;
      _drop();
      _incoming.close();
    });
    _load();
    return const RemoteState();
  }

  /// Bağlıyken ve yeniden bağlanırken ön plan bildirimi açık kalır.
  void _keep(LinkKeeper keeper, RemoteState s) {
    final name = s.target?.name ?? 'bilgisayar';
    switch (s.phase) {
      case LinkPhase.connected:
        keeper.show(
          '$name bağlı',
          'Pano, dosyalar ve bildirimler bu bilgisayarla eşleşiyor.',
        );
      case LinkPhase.reconnecting:
        keeper.show('$name aranıyor', 'Bağlantı koptu, yeniden deneniyor.');
      case LinkPhase.idle ||
          LinkPhase.failed ||
          LinkPhase.connecting ||
          LinkPhase.verifying:
        keeper.hide();
    }
  }

  Future<void> _load() async {
    final hosts = await ref.read(deviceRepositoryProvider).all();
    state = state.copyWith(hosts: hosts);
    if (hosts.isNotEmpty) connect(hosts.first);
  }

  /// QR kodundan okunan metin. Köprü daveti değilse false.
  bool pairWithInvite(String raw) {
    final invite = PairingInvite.parse(raw);
    if (invite == null) return false;
    _run(
      PairedDevice(
        id: '',
        name: invite.name,
        publicKey: invite.hostKey,
        lastSeen: DateTime.now(),
        addresses: invite.addresses,
      ),
      () => _client.pairWithInvite(
        invite,
        onVerify: (v) =>
            state = state.copyWith(phase: LinkPhase.verifying, verification: v),
      ),
      fresh: true,
    );
    return true;
  }

  void pairWithCode(String address, String code, {int? port}) {
    final a = address.trim();
    _run(
      PairedDevice(
        id: '',
        name: a,
        publicKey: const [],
        lastSeen: DateTime.now(),
        addresses: [a],
        port: port,
      ),
      () => _client.pairWithCode(
        address: a,
        port: port ?? defaultPort,
        code: code.trim(),
        onVerify: (v) =>
            state = state.copyWith(phase: LinkPhase.verifying, verification: v),
      ),
      fresh: true,
    );
  }

  void connect(PairedDevice host) {
    _wanted = host.id;
    _run(host, () => _client.reconnect(host), fresh: false);
  }

  Future<void> _run(
    PairedDevice target,
    Future<RemoteSession> Function() open, {
    required bool fresh,
  }) async {
    _drop();
    final my = ++_attempt;
    if (fresh) _wanted = null;
    state = state.copyWith(
      phase: LinkPhase.connecting,
      target: target,
      clearError: true,
      clearVerification: true,
      justPaired: false,
    );
    try {
      final s = await open();
      if (my != _attempt) {
        await s.channel.close();
        return;
      }
      _attach(s, fresh: fresh);
    } on PairingFailure catch (e) {
      if (my != _attempt) return;
      if (!fresh && e.retryable && _wanted == target.id) {
        _retryLater(target, 1);
        return;
      }
      state = state.copyWith(phase: LinkPhase.failed, error: e.message);
    }
  }

  /// Kopan bağlantıyı artan aralıklarla (en çok 15 sn) yeniden dener.
  void _retryLater(PairedDevice host, int seconds) {
    final my = _attempt;
    final since = _retrySince ??= DateTime.now();
    if (DateTime.now().difference(since) > _giveUpAfter) {
      _retrySince = null;
      _wanted = null;
      state = state.copyWith(
        phase: LinkPhase.failed,
        target: host,
        error: 'Bilgisayara 10 dakikadır ulaşılamıyor.',
      );
      return;
    }
    state = state.copyWith(phase: LinkPhase.reconnecting, target: host);
    Future.delayed(Duration(seconds: seconds), () async {
      bool stale() => _disposed || my != _attempt || _wanted != host.id;
      if (stale() || _session != null) return;
      try {
        final s = await _client.reconnect(host);
        if (stale()) {
          await s.channel.close();
          return;
        }
        _attach(s, fresh: false);
      } on PairingFailure catch (e) {
        if (stale()) return;
        if (e.retryable) {
          _retryLater(host, math.min(seconds * 2, 15));
        } else {
          state = state.copyWith(phase: LinkPhase.failed, error: e.message);
        }
      }
    });
  }

  Future<void> _attach(RemoteSession s, {required bool fresh}) async {
    if (_disposed) {
      await s.channel.close();
      return;
    }
    _session = s;
    _wanted = s.host.id;
    _retrySince = null;
    _sub = s.channel.packets.listen(_onPacket);
    s.channel.done.then((_) => _onClosed(s));
    _pending.clear();
    _pinger = Timer.periodic(
      s.viaRelay ? _relayPingEvery : _pingEvery,
      (_) => _ping(),
    );
    if (fresh) HapticFeedback.mediumImpact();

    state = state.copyWith(
      phase: LinkPhase.connected,
      target: s.host,
      rtts: const [],
      since: DateTime.now(),
      justPaired: fresh,
      viaRelay: s.viaRelay,
      clearError: true,
    );
    _ping();
    final repo = ref.read(deviceRepositoryProvider);
    await repo.save(s.host);
    final hosts = await repo.all();
    state = state.copyWith(hosts: hosts);
  }

  void _onPacket(Packet p) {
    if (p is! Pong) {
      if (p is! Ping) _incoming.add(p);
      return;
    }
    final sent = _pending.remove(p.at);
    if (sent == null) return;
    _record(DateTime.now().difference(sent).inMilliseconds);
  }

  void _ping() {
    final s = _session;
    if (s == null) return;
    final now = DateTime.now();
    _pending.removeWhere((at, sent) {
      final lost =
          now.difference(sent) > (s.viaRelay ? _relayPingLost : _pingLost);
      if (lost) _record(null);
      return lost;
    });
    final at = now.microsecondsSinceEpoch;
    _pending[at] = now;
    s.channel.send(Ping(at)).catchError((_) {});
  }

  void _record(int? rtt) {
    final list = [...state.rtts, rtt];
    state = state.copyWith(
      rtts: list.length > _window ? list.sublist(list.length - _window) : list,
    );
  }

  void _onClosed(RemoteSession s) {
    if (_session != s) return;
    _drop();
    final host = s.host;
    if (!_disposed && _wanted == host.id) {
      _retryLater(host, 1);
    } else if (!_disposed) {
      state = state.copyWith(phase: LinkPhase.idle);
    }
  }

  void _drop() {
    _pinger?.cancel();
    _pinger = null;
    _sub?.cancel();
    _sub = null;
    final s = _session;
    _session = null;
    s?.channel.close();
  }

  /// Bağlıysa paketi bilgisayara yollar; bağlı değilse false.
  bool send(Packet p) {
    final s = _session;
    if (s == null) return false;
    s.channel.send(p).catchError((_) {});
    return true;
  }

  /// [send] gibi, ama sonucu bekler; bağlı değilse hata verir (dosya
  /// aktarımı yarıda kalmasın diye).
  Future<void> deliver(Packet p) {
    final s = _session;
    if (s == null) return Future.error(StateError('Bağlı değil'));
    return s.channel.send(p);
  }

  /// Kutlama ekranından panoya geç.
  void dismissPaired() => state = state.copyWith(justPaired: false);

  void disconnect() {
    _wanted = null;
    _retrySince = null;
    _attempt++;
    _drop();
    state = state.copyWith(phase: LinkPhase.idle, clearVerification: true);
  }

  /// Bağlanmayı bırak (bekleme, hata ekranları).
  void cancel() => disconnect();

  Future<void> forget(PairedDevice host) async {
    if (state.target?.id == host.id) disconnect();
    final repo = ref.read(deviceRepositoryProvider);
    await repo.remove(host.id);
    final hosts = await repo.all();
    state = state.copyWith(hosts: hosts);
  }
}

final remoteViewModelProvider = NotifierProvider<RemoteViewModel, RemoteState>(
  RemoteViewModel.new,
);
