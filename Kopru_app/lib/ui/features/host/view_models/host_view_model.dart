import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/net/host_server.dart';
import '../../../../domain/models/paired_device.dart';
import '../../../../domain/models/pairing_invite.dart';
import '../../../core/providers.dart';

/// Elle kodla gelen, kullanıcı onayı bekleyen eşleşme.
class PendingPairing {
  const PendingPairing(this.deviceName, this.verification);
  final String deviceName;
  final String verification;
}

class HostState {
  const HostState({
    this.invite,
    this.code,
    this.devices = const [],
    this.connected,
    this.since,
    this.pending,
    this.error,
  });

  final PairingInvite? invite;

  /// Elle girilecek 6 hane.
  final String? code;
  final List<PairedDevice> devices;
  final PairedDevice? connected;
  final DateTime? since;
  final PendingPairing? pending;
  final String? error;

  HostState copyWith({
    PairingInvite? invite,
    String? code,
    List<PairedDevice>? devices,
    PairedDevice? connected,
    DateTime? since,
    PendingPairing? pending,
    String? error,
    bool clearConnected = false,
    bool clearPending = false,
  }) => HostState(
    invite: invite ?? this.invite,
    code: code ?? this.code,
    devices: devices ?? this.devices,
    connected: clearConnected ? null : connected ?? this.connected,
    since: clearConnected ? null : since ?? this.since,
    pending: clearPending ? null : pending ?? this.pending,
    error: error ?? this.error,
  );
}

class HostViewModel extends Notifier<HostState> {
  late HostServer _server;
  HostSession? _session;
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
    state = state.copyWith(
      devices: await ref.read(deviceRepositoryProvider).all(),
    );
    await _refreshInvite();
  }

  Future<void> _refreshInvite() async {
    state = state.copyWith(
      invite: await _server.invite(),
      code: _server.secret.code,
    );
  }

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

  void _onSession(HostSession s) {
    // Tek telefon: yenisi gelince eskisi kapanır.
    final old = _session;
    _session = s;
    old?.channel.close();
    state = state.copyWith(connected: s.device, since: DateTime.now());
    s.channel.done.then((_) {
      if (_session != s) return;
      _session = null;
      state = state.copyWith(clearConnected: true);
    });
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
