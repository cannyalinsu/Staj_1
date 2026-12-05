import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/clipboard/clipboard_sync.dart';
import '../../../../data/input/input_dispatcher.dart';
import '../../../../data/services/windows_files.dart';
import '../../../../data/services/windows_tray.dart';
import '../../../../data/transfer/transfer_engine.dart';
import '../../../../data/net/host_server.dart';
import '../../../../data/screen/screen_share.dart';
import '../../../../domain/models/paired_device.dart';
import '../../../../domain/models/pairing_invite.dart';
import '../../../../domain/models/transfer.dart';
import '../../../../domain/protocol/packet.dart';
import '../../../core/providers.dart';

/// Elle kodla gelen, kullanıcı onayı bekleyen eşleşme.
class PendingPairing {
  const PendingPairing(this.deviceName, this.verification);
  final String deviceName;
  final String verification;
}

class ClipEntry {
  const ClipEntry(this.text, {required this.incoming, required this.at});
  final String text;

  /// Telefondan geldiyse true.
  final bool incoming;
  final DateTime at;
}

/// Telefondan yansıyan bildirim.
class MirroredNotice {
  const MirroredNotice({
    required this.key,
    required this.app,
    required this.package,
    required this.title,
    required this.text,
    required this.at,
  });
  final String key;
  final String app;
  final String package;
  final String title;
  final String text;
  final DateTime at;
}

class HostState {
  const HostState({
    this.invite,
    this.code,
    this.devices = const [],
    this.connected,
    this.since,
    this.pending,
    this.screenAsk,
    this.screenSharing = false,
    this.error,
    this.activity,
    this.activityAt,
    this.clip,
    this.transfers = const [],
    this.notices = const [],
    this.icons = const {},
    this.phoneMedia,
    this.quiet = false,
    this.pairingOpen = false,
    this.pairingUntil,
    this.relayOn = false,
    this.relayAvailable = false,
    this.viaRelay = false,
  });

  /// "Telefon ekle" açıkken QR daveti; kapalıyken null.
  final PairingInvite? invite;

  /// QR ve kod geçerli mi; [pairingUntil] kapanış anı.
  final bool pairingOpen;
  final DateTime? pairingUntil;

  /// Uzaktan erişim: eşleşmiş telefonlar farklı ağdan aracıyla bağlanır.
  final bool relayOn;

  /// Uygulamada aracı sunucu adresi var mı?
  final bool relayAvailable;

  /// Bağlı telefon aracı üstünden geldi.
  final bool viaRelay;

  /// Elle girilecek 6 hane.
  final String? code;
  final List<PairedDevice> devices;
  final PairedDevice? connected;
  final DateTime? since;
  final PendingPairing? pending;

  /// Ekranı görmek isteyen telefonun adı (onay bekleniyor).
  final String? screenAsk;

  /// Ekran telefona akıyor.
  final bool screenSharing;
  final String? error;

  /// Telefondan gelen son komut türü ("Touchpad", "Klavye").
  final String? activity;
  final DateTime? activityAt;

  /// Son eşitlenen pano metni ve yönü. Yalnız bellekte tutulur.
  final ClipEntry? clip;

  /// Yeniden eskiye dosya aktarımları (bu açılışta).
  final List<Transfer> transfers;

  /// Yeniden eskiye telefon bildirimleri.
  final List<MirroredNotice> notices;

  /// Paket adına göre uygulama simgeleri (PNG).
  final Map<String, Uint8List> icons;

  /// Telefonda çalan medya; başlığı yoksa çalan yok.
  final PhoneMedia? phoneMedia;

  /// Açıkken Windows bildirimi gösterilmez, yalnız listeye düşer.
  final bool quiet;

  HostState copyWith({
    PairingInvite? invite,
    String? code,
    List<PairedDevice>? devices,
    PairedDevice? connected,
    DateTime? since,
    PendingPairing? pending,
    String? screenAsk,
    bool? screenSharing,
    bool clearScreenAsk = false,
    String? error,
    String? activity,
    DateTime? activityAt,
    ClipEntry? clip,
    List<Transfer>? transfers,
    List<MirroredNotice>? notices,
    Map<String, Uint8List>? icons,
    PhoneMedia? phoneMedia,
    bool? quiet,
    bool? pairingOpen,
    DateTime? pairingUntil,
    bool? relayOn,
    bool? relayAvailable,
    bool? viaRelay,
    bool clearInvite = false,
    bool clearConnected = false,
    bool clearPending = false,
  }) => HostState(
    invite: clearInvite ? null : invite ?? this.invite,
    code: clearInvite ? null : code ?? this.code,
    devices: devices ?? this.devices,
    connected: clearConnected ? null : connected ?? this.connected,
    since: clearConnected ? null : since ?? this.since,
    pending: clearPending ? null : pending ?? this.pending,
    screenAsk: clearScreenAsk ? null : screenAsk ?? this.screenAsk,
    screenSharing: screenSharing ?? this.screenSharing,
    error: error ?? this.error,
    activity: clearConnected ? null : activity ?? this.activity,
    activityAt: clearConnected ? null : activityAt ?? this.activityAt,
    clip: clip ?? this.clip,
    transfers: transfers ?? this.transfers,
    notices: notices ?? this.notices,
    icons: icons ?? this.icons,
    phoneMedia: clearConnected ? null : phoneMedia ?? this.phoneMedia,
    quiet: quiet ?? this.quiet,
    pairingOpen: pairingOpen ?? this.pairingOpen,
    pairingUntil: clearInvite ? null : pairingUntil ?? this.pairingUntil,
    relayOn: relayOn ?? this.relayOn,
    relayAvailable: relayAvailable ?? this.relayAvailable,
    viaRelay: viaRelay ?? this.viaRelay,
  );
}

class HostViewModel extends Notifier<HostState> {
  late HostServer _server;
  HostSession? _session;
  TransferEngine? _files;
  Completer<bool>? _answer;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  HostState build() {
    final devices = ref.read(deviceRepositoryProvider);
    _server = HostServer(
      identity: ref.read(identityProvider),
      devices: devices,
      confirm: _ask,
    );
    _subs
      ..add(_server.sessions.listen(_onSession))
      ..add(_server.secretChanges.listen((_) => _refreshInvite()))
      ..add(devices.changes.listen((d) => state = state.copyWith(devices: d)));
    ref.onDispose(() {
      for (final s in _subs) {
        s.cancel();
      }
      _files?.close();
      _session?.channel.close();
      _server.stop();
    });
    _start();
    return const HostState();
  }

  Future<void> _start() async {
    try {
      await _server.start();
    } on SocketException {
      state = state.copyWith(
        error:
            'Port $defaultPort kullanımda. Köprü başka bir pencerede '
            'açık olabilir.',
      );
      return;
    }
    // Önce bekle, sonra kopyala: bekleme sırasında gelen değişiklikler
    // (bağlantı, cihaz) eski durumla ezilmesin.
    final devices = await ref.read(deviceRepositoryProvider).all();
    state = state.copyWith(devices: devices);
    await _refreshInvite();
    await _loadRelay();
  }

  Future<void> _refreshInvite() async {
    if (!_server.pairingOpen) {
      state = state.copyWith(pairingOpen: false, clearInvite: true);
      return;
    }
    final invite = await _server.invite();
    // Beklerken pencere kapanmış olabilir.
    if (!_server.pairingOpen) return;
    state = state.copyWith(
      invite: invite,
      code: _server.secret.code,
      pairingOpen: true,
      pairingUntil: _server.pairingUntil,
    );
  }

  /// "Telefon ekle": QR ve kod 2 dakika geçerli olur.
  late final File _relayFile = File(
    '${ref.read(appDirProvider).path}/relay.json',
  );

  Future<void> _loadRelay() async {
    final relay = ref.read(relayProvider);
    var on = false;
    try {
      on = (jsonDecode(await _relayFile.readAsString()) as Map)['on'] == true;
    } on Object {
      // İlk açılış: kapalı. Kullanıcı açıkça açar.
    }
    state = state.copyWith(relayAvailable: relay != null, relayOn: on);
    if (on && relay != null) await _server.startRelay(relay);
  }

  /// Uzaktan erişimi açar/kapatır; kapatınca aracıdan gelen oturum düşer.
  Future<void> toggleRelay() async {
    final relay = ref.read(relayProvider);
    if (relay == null) return;
    final on = !state.relayOn;
    state = state.copyWith(relayOn: on);
    if (on) {
      await _server.startRelay(relay);
    } else {
      _server.stopRelay();
    }
    await _relayFile.writeAsString(jsonEncode({'on': on}));
  }

  void openPairing() => _server.openPairing();

  void closePairing() => _server.closePairing();

  /// QR ve kodu yeniler (ör. ekran başkasına göründüyse).
  void renewCode() => _server.renewSecret();

  Future<bool> _ask(String deviceName, String verification) {
    _answer?.complete(false);
    final c = _answer = Completer<bool>();
    state = state.copyWith(pending: PendingPairing(deviceName, verification));
    return c.future
        .timeout(const Duration(seconds: 80), onTimeout: () => false)
        .whenComplete(() {
          if (_answer == c) {
            _answer = null;
            state = state.copyWith(clearPending: true);
          }
        });
  }

  void answer(bool accept) {
    final c = _answer;
    if (c != null && !c.isCompleted) c.complete(accept);
  }

  // --- Ekran yansıtma ---

  ScreenShare? _share;

  /// Bu oturumda ekran izni verildi mi? Oturum bitince ya da bilgisayarda
  /// durdurulunca sıfırlanır.
  var _screenAllowed = false;
  Completer<bool>? _screenAnswer;

  bool _screenPacket(Packet p, HostSession s) {
    switch (p) {
      case ScreenStart():
        unawaited(_startScreen(s, p));
      case ScreenAck(:final seq):
        _share?.ack(seq);
      case ScreenStop():
        _share?.stop();
        state = state.copyWith(screenSharing: false);
      default:
        return false;
    }
    return true;
  }

  Future<void> _startScreen(HostSession s, ScreenStart p) async {
    final source = ref.read(screenSourceProvider);
    String? deny;
    if (source == null) {
      deny = 'Bu bilgisayar ekran paylaşamıyor.';
    } else if (s.viaRelay) {
      deny = 'Ekran yansıtma yalnız aynı Wi-Fi ağında çalışır.';
    } else if (!_screenAllowed) {
      _screenAllowed = await _askScreen(s.device.name);
      if (!_screenAllowed) deny = 'Bilgisayarda reddedildi.';
    }
    if (_session != s) return;
    if (deny != null) {
      s.channel.send(ScreenStop(reason: deny)).catchError((_) {});
      return;
    }
    final share = _share ??= ScreenShare(source: source!, send: s.channel.send);
    final first = !share.active;
    share.start(maxWidth: p.maxWidth, quality: p.quality);
    state = state.copyWith(screenSharing: true);
    if (first) {
      WindowsTray.instance.balloon(
        'Ekranın telefonda görünüyor',
        '${s.device.name} ekranı görüyor ve kontrol edebilir. Durdurmak için '
            'Köprü penceresinde "Durdur"a bas.',
      );
    }
  }

  Future<bool> _askScreen(String deviceName) {
    _screenAnswer?.complete(false);
    final c = _screenAnswer = Completer<bool>();
    state = state.copyWith(screenAsk: deviceName);
    // Pencere tepside olabilir: soru görünsün.
    WindowsTray.instance.show();
    return c.future
        .timeout(const Duration(seconds: 60), onTimeout: () => false)
        .whenComplete(() {
          if (_screenAnswer == c) {
            _screenAnswer = null;
            state = state.copyWith(clearScreenAsk: true);
          }
        });
  }

  void answerScreen(bool accept) {
    final c = _screenAnswer;
    if (c != null && !c.isCompleted) c.complete(accept);
  }

  /// Bilgisayardaki kullanıcı paylaşımı keser; telefon yeniden isterse
  /// yine sorulur.
  void stopScreen() {
    _share?.stop();
    _screenAllowed = false;
    state = state.copyWith(screenSharing: false);
    _session?.channel
        .send(const ScreenStop(reason: 'Bilgisayarda durduruldu.'))
        .catchError((_) {});
  }

  void _resetScreen() {
    _share?.stop();
    _share = null;
    _screenAllowed = false;
    answerScreen(false);
    state = state.copyWith(screenSharing: false);
  }

  void _onSession(HostSession s) {
    // Tek telefon: yenisi gelince eskisi kapanır.
    final old = _session;
    _session = s;
    old?.channel.close();
    _resetScreen();
    state = state.copyWith(
      connected: s.device,
      since: DateTime.now(),
      viaRelay: s.viaRelay,
    );
    WindowsTray.instance.status('Köprü · ${s.device.name} bağlı');
    final input = InputDispatcher(ref.read(inputSinkProvider));
    final clip = ClipboardSync(
      ref.read(systemClipboardProvider),
      send: (t) => s.channel.send(ClipboardUpdate(t)),
      onChange: (t, {required incoming}) => state = state.copyWith(
        clip: ClipEntry(t, incoming: incoming, at: DateTime.now()),
      ),
    )..start();
    _files?.close();
    final files = _files = TransferEngine(
      send: s.channel.send,
      store: ref.read(fileStoreProvider),
    );
    files.changes.listen(_onTransfer);
    final sub = s.channel.packets.listen((p) {
      if (files.handle(p)) return;
      if (_mirror(p)) return;
      if (_screenPacket(p, s)) return;
      if (p is ClipboardUpdate) {
        clip.receive(p.text);
      } else if (input.handle(p)) {
        _noteActivity(p);
      }
    });
    s.channel.done.then((_) {
      clip.stop();
      files.close();
      if (_files == files) _files = null;
      sub.cancel();
      if (_session != s) return;
      _session = null;
      _resetScreen();
      state = state.copyWith(clearConnected: true);
      WindowsTray.instance.status('Köprü · telefon bekleniyor');
    });
  }

  /// Son komut bilgisini günceller; her fare hareketinde değil, tür
  /// değişince ya da saniyede bir.
  void _noteActivity(Packet p) {
    final kind = switch (p) {
      TypeText() || KeyPress() => 'Klavye',
      _ => 'Touchpad',
    };
    final now = DateTime.now();
    final last = state.activityAt;
    if (kind == state.activity &&
        last != null &&
        now.difference(last) < const Duration(seconds: 1)) {
      return;
    }
    state = state.copyWith(activity: kind, activityAt: now);
  }

  /// Bildirim ve telefon medyası paketleri.
  bool _mirror(Packet p) {
    switch (p) {
      case NotificationPosted():
        final icon = p.icon;
        if (icon != null) {
          try {
            state = state.copyWith(
              icons: {...state.icons, p.package: base64Decode(icon)},
            );
          } on FormatException {
            // Bozuk simge: baş harfle gösterilir.
          }
        }
        final n = MirroredNotice(
          key: p.key,
          app: p.app,
          package: p.package,
          title: p.title,
          text: p.text,
          at: DateTime.fromMillisecondsSinceEpoch(p.at),
        );
        final list = [
          n,
          for (final o in state.notices)
            if (o.key != n.key) o,
        ];
        state = state.copyWith(
          notices: list.length > 50 ? list.sublist(0, 50) : list,
        );
        if (!state.quiet) {
          WindowsTray.instance.balloon(
            p.title.isEmpty ? p.app : '${p.app} · ${p.title}',
            p.text,
          );
        }
      case NotificationRemoved(:final key):
        _dropNotice(key);
      case PhoneMedia():
        state = state.copyWith(phoneMedia: p);
      default:
        return false;
    }
    return true;
  }

  void _dropNotice(String key) => state = state.copyWith(
    notices: [
      for (final o in state.notices)
        if (o.key != key) o,
    ],
  );

  /// Bilgisayarda kapatılan bildirim telefondan da silinir.
  void dismissNotice(MirroredNotice n) {
    _session?.channel.send(NotificationDismiss(n.key)).catchError((_) {});
    _dropNotice(n.key);
  }

  void clearNotices() => state = state.copyWith(notices: const []);

  void toggleQuiet() => state = state.copyWith(quiet: !state.quiet);

  /// Telefonda çalan medyaya komut ([PhoneMediaCommand.actions]).
  void phoneMedia(String action) =>
      _session?.channel.send(PhoneMediaCommand(action)).catchError((_) {});

  void _onTransfer(Transfer t) {
    final list = [
      for (final o in state.transfers)
        if (o.key != t.key) o,
    ];
    final at = state.transfers.indexWhere((o) => o.key == t.key);
    // Yeni aktarım başa; var olan yerinde güncellenir.
    if (at < 0) {
      list.insert(0, t);
    } else {
      list.insert(at, t);
    }
    state = state.copyWith(
      transfers: list.length > 30 ? list.sublist(0, 30) : list,
    );
  }

  /// Bağlı telefona dosya gönderir (sürükle-bırak ya da seçme penceresi).
  Future<void> sendFiles(List<String> paths) async {
    final files = _files;
    if (files == null) return;
    for (final p in paths) {
      final f = File(p);
      if (await f.exists()) await files.sendFile(f);
    }
  }

  Future<void> pickAndSend() => sendFiles(WindowsFiles.pick());

  void cancelTransfer(Transfer t) => _files?.cancel(t);

  void openTransfer(Transfer t) {
    final where = t.location;
    if (where != null) WindowsFiles.reveal(where);
  }

  void disconnect() => _session?.channel.close();

  Future<void> forget(PairedDevice d) async {
    if (_session?.device.id == d.id) disconnect();
    await ref.read(deviceRepositoryProvider).remove(d.id);
  }
}

final hostViewModelProvider = NotifierProvider<HostViewModel, HostState>(
  HostViewModel.new,
);
