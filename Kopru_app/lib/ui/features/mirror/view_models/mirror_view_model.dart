import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/notification_bridge.dart';
import '../../../../domain/protocol/packet.dart';
import '../../../core/providers.dart';
import '../../remote/view_models/remote_view_model.dart';

/// Bildirimi görülen bir uygulama.
class MirrorApp {
  const MirrorApp(this.package, this.name, {this.count = 0});
  final String package;
  final String name;

  /// Bu açılışta iletilen bildirim sayısı.
  final int count;
}

class MirrorState {
  const MirrorState({
    this.access = false,
    this.enabled = true,
    this.sent = 0,
    this.apps = const {},
    this.muted = const {},
    this.private = false,
  });

  /// Açıkken bilgisayara yalnız uygulama adı gider, başlık ve metin gitmez
  /// (doğrulama kodu, banka mesajı başkasının ekranında görünmesin).
  final bool private;

  /// Ayarlar'da bildirim erişimi verildi mi.
  final bool access;

  /// Kullanıcı yansıtmayı açık tuttu mu.
  final bool enabled;

  /// Bu açılışta bilgisayara giden bildirim sayısı.
  final int sent;

  /// Paket adına göre, bildirimi görülen uygulamalar.
  final Map<String, MirrorApp> apps;

  /// Susturulan paketler (kalıcı).
  final Set<String> muted;

  bool get active => access && enabled;

  MirrorState copyWith({
    bool? access,
    bool? enabled,
    int? sent,
    Map<String, MirrorApp>? apps,
    Set<String>? muted,
    bool? private,
  }) => MirrorState(
    access: access ?? this.access,
    enabled: enabled ?? this.enabled,
    sent: sent ?? this.sent,
    apps: apps ?? this.apps,
    muted: muted ?? this.muted,
    private: private ?? this.private,
  );
}

/// Telefon tarafı: bildirimleri ve çalan medyayı bilgisayara yansıtır;
/// bilgisayardan gelen kapatma ve medya komutlarını uygular.
class MirrorViewModel extends Notifier<MirrorState> {
  late final File _file = File('${ref.read(appDirProvider).path}/mirror.json');

  /// Bu bağlantıda simgesi gönderilen paketler.
  final _iconSent = <String>{};
  MediaInfo _media = const MediaInfo();

  RemoteViewModel get _remote => ref.read(remoteViewModelProvider.notifier);

  @override
  MirrorState build() {
    NotificationBridge.listen(
      onPosted: _onPosted,
      onRemoved: (k) => _send(NotificationRemoved(k)),
      onMedia: (m) {
        _media = m;
        _sendMedia();
      },
    );
    final sub = _remote.incoming.listen(_onPacket);
    ref.listen(remoteViewModelProvider.select((s) => s.phase), (_, phase) {
      if (phase != LinkPhase.connected) return;
      _iconSent.clear();
      _sendMedia();
    });
    // Ayarlar'dan dönünce izin yeniden denetlenir.
    final life = AppLifecycleListener(onResume: refresh);
    ref.onDispose(() {
      sub.cancel();
      life.dispose();
      NotificationBridge.stop();
    });
    _load();
    return const MirrorState();
  }

  Future<void> _load() async {
    try {
      final m = jsonDecode(await _file.readAsString()) as Map<String, Object?>;
      state = state.copyWith(
        enabled: m['enabled'] != false,
        muted: {for (final p in m['muted'] as List? ?? const []) '$p'},
        private: m['private'] == true,
      );
    } on Object {
      // İlk açılış ya da bozuk dosya: varsayılanlar.
    }
    await refresh();
  }

  Future<void> _save() => _file.writeAsString(
    jsonEncode({
      'enabled': state.enabled,
      'muted': state.muted.toList(),
      'private': state.private,
    }),
  );

  Future<void> refresh() async {
    final access = await NotificationBridge.hasAccess();
    state = state.copyWith(access: access);
    if (access) {
      _media = await NotificationBridge.media();
      _sendMedia();
    }
  }

  void _send(Packet p) {
    if (state.active) _remote.send(p);
  }

  void _sendMedia() {
    final m = _media;
    _send(
      PhoneMedia(
        app: m.app,
        title: m.title,
        artist: m.artist,
        playing: m.playing,
      ),
    );
  }

  void _onPosted(PhoneNotice n) {
    final known = state.apps[n.package];
    final apps = {
      ...state.apps,
      n.package: MirrorApp(n.package, n.app, count: (known?.count ?? 0) + 1),
    };
    state = state.copyWith(apps: apps);
    if (!state.active || state.muted.contains(n.package)) return;
    final icon = n.icon;
    final withIcon = icon != null && _iconSent.add(n.package);
    final sent = _remote.send(
      NotificationPosted(
        key: n.key,
        app: n.app,
        package: n.package,
        title: state.private ? '' : n.title,
        text: state.private ? 'Yeni bildirim' : n.text,
        at: n.at,
        icon: withIcon ? base64Encode(icon) : null,
      ),
    );
    if (sent) {
      state = state.copyWith(sent: state.sent + 1);
    } else if (withIcon) {
      _iconSent.remove(n.package);
    }
  }

  void _onPacket(Packet p) {
    if (!state.active) return;
    switch (p) {
      case NotificationDismiss(:final key):
        NotificationBridge.dismiss(key);
      case PhoneMediaCommand(:final action)
          when PhoneMediaCommand.actions.contains(action):
        NotificationBridge.mediaCommand(action);
      default:
    }
  }

  Future<void> openSettings() => NotificationBridge.openSettings();

  void toggle() {
    // Kapanırken bilgisayardaki "telefonda çalıyor" da silinsin.
    if (state.active) _remote.send(const PhoneMedia());
    state = state.copyWith(enabled: !state.enabled);
    _save();
    if (state.active) _sendMedia();
  }

  void togglePrivate() {
    state = state.copyWith(private: !state.private);
    _save();
  }

  void toggleMute(String package) {
    final muted = {...state.muted};
    if (!muted.remove(package)) muted.add(package);
    state = state.copyWith(muted: muted);
    _save();
  }
}

final mirrorViewModelProvider = NotifierProvider<MirrorViewModel, MirrorState>(
  MirrorViewModel.new,
);
