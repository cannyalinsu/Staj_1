import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/share_intake.dart';
import '../../../../domain/protocol/packet.dart';
import '../../remote/view_models/remote_view_model.dart';
import '../../transfer/view_models/transfer_view_model.dart';

class ClipItem {
  const ClipItem(
    this.text, {
    required this.fromComputer,
    required this.at,
    required this.onPhone,
  });
  final String text;
  final bool fromComputer;
  final DateTime at;

  /// Telefon panosuna yazıldı mı (otomatik alındı ya da buradan gitti).
  final bool onPhone;
}

class ClipboardState {
  const ClipboardState({
    this.autoReceive = true,
    this.items = const [],
    this.queued,
    this.notice,
    this.noticeId = 0,
  });

  /// Bilgisayardan gelen metin telefon panosuna kendiliğinden yazılsın mı.
  final bool autoReceive;

  /// Yeniden eskiye. Şifre içerebilir: yalnız bellekte, diske yazılmaz.
  final List<ClipItem> items;

  /// Bağlantı yokken paylaşılan, bağlanınca gidecek metin.
  final String? queued;

  /// Ekranın altında kısa bilgi; [noticeId] her yenisinde artar.
  final String? notice;
  final int noticeId;

  ClipboardState copyWith({
    bool? autoReceive,
    List<ClipItem>? items,
    String? queued,
    bool clearQueued = false,
  }) => ClipboardState(
    autoReceive: autoReceive ?? this.autoReceive,
    items: items ?? this.items,
    queued: clearQueued ? null : queued ?? this.queued,
    notice: notice,
    noticeId: noticeId,
  );

  ClipboardState withNotice(String text) => ClipboardState(
    autoReceive: autoReceive,
    items: items,
    queued: queued,
    notice: text,
    noticeId: noticeId + 1,
  );
}

/// Telefon tarafı pano: bilgisayardan geleni alır, telefon panosunu ve
/// paylaşılan metni yollar.
class ClipboardViewModel extends Notifier<ClipboardState> {
  static const _keep = 20;

  RemoteViewModel get _remote => ref.read(remoteViewModelProvider.notifier);

  @override
  ClipboardState build() {
    final sub = _remote.incoming.listen(_onPacket);
    ref.listen(remoteViewModelProvider.select((s) => s.phase), (_, phase) {
      if (phase == LinkPhase.connected) _flushQueued();
    });
    // Paylaşılan dosyalar aktarım tarafına gider.
    ShareIntake.listen(
      onText: _onShared,
      onFiles: (f) =>
          ref.read(transferViewModelProvider.notifier).sendPicked(f),
    );
    ref.onDispose(() {
      sub.cancel();
      ShareIntake.stop();
    });
    return const ClipboardState();
  }

  void _add(String text, {required bool fromComputer, bool onPhone = true}) {
    final list = [
      ClipItem(
        text,
        fromComputer: fromComputer,
        at: DateTime.now(),
        onPhone: onPhone,
      ),
      ...state.items.where((i) => i.text != text),
    ];
    state = state.copyWith(
      items: list.length > _keep ? list.sublist(0, _keep) : list,
    );
  }

  void _onPacket(Packet p) {
    if (p is! ClipboardUpdate || p.text.isEmpty) return;
    _add(p.text, fromComputer: true, onPhone: state.autoReceive);
    if (state.autoReceive) {
      Clipboard.setData(ClipboardData(text: p.text));
    }
  }

  /// Telefon panosundaki metni bilgisayar panosuna yollar.
  Future<void> sendPhoneClipboard() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || text.isEmpty) {
      state = state.withNotice('Telefon panosu boş.');
      return;
    }
    final latest = state.items.firstOrNull;
    if (latest != null && latest.text == text) {
      state = state.withNotice('Bu metin bilgisayarda zaten var.');
      return;
    }
    _push(text, 'Bilgisayar panosuna gönderildi.');
  }

  /// Geçmişteki bir metni yeniden bilgisayara yollar.
  void sendItem(ClipItem item) =>
      _push(item.text, 'Bilgisayar panosuna gönderildi.');

  bool _push(String text, String done) {
    if (text.length > ClipboardUpdate.maxLength) {
      state = state.withNotice('Metin çok uzun.');
      return false;
    }
    if (!_remote.send(ClipboardUpdate(text))) {
      state = state.withNotice('Bilgisayara bağlı değil.');
      return false;
    }
    HapticFeedback.lightImpact();
    _add(text, fromComputer: false);
    state = state.withNotice(done);
    return true;
  }

  Future<void> copyToPhone(ClipItem item) async {
    await Clipboard.setData(ClipboardData(text: item.text));
    state = state
        .copyWith(
          items: [
            for (final i in state.items)
              i == item
                  ? ClipItem(
                      i.text,
                      fromComputer: i.fromComputer,
                      at: i.at,
                      onPhone: true,
                    )
                  : i,
          ],
        )
        .withNotice('Telefona kopyalandı.');
  }

  void toggleAutoReceive() =>
      state = state.copyWith(autoReceive: !state.autoReceive);

  void clear() => state = state.copyWith(items: const []);

  void _onShared(String text) {
    if (text.length > ClipboardUpdate.maxLength) {
      state = state.withNotice('Metin çok uzun.');
    } else if (_remote.send(ClipboardUpdate(text))) {
      _add(text, fromComputer: false);
      state = state.withNotice('Paylaşılan metin bilgisayara gönderildi.');
    } else {
      state = state
          .copyWith(queued: text)
          .withNotice('Bağlanınca bilgisayara gönderilecek.');
    }
  }

  void _flushQueued() {
    final text = state.queued;
    if (text == null) return;
    state = state.copyWith(clearQueued: true);
    _onShared(text);
  }
}

final clipboardViewModelProvider =
    NotifierProvider<ClipboardViewModel, ClipboardState>(
      ClipboardViewModel.new,
    );
