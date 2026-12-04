import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/android_files.dart';
import '../../../../data/transfer/transfer_engine.dart';
import '../../../../domain/models/transfer.dart';
import '../../../core/providers.dart';
import '../../remote/view_models/remote_view_model.dart';

class TransferState {
  const TransferState({
    this.transfers = const [],
    this.queued = const [],
    this.notice,
    this.noticeId = 0,
  });

  /// Yeniden eskiye, bu açılıştaki aktarımlar.
  final List<Transfer> transfers;

  /// Bağlantı yokken paylaşılan, bağlanınca gidecek dosyalar.
  final List<PickedFile> queued;

  final String? notice;
  final int noticeId;

  /// Ekranın üstünde büyük gösterilen, süren aktarım.
  Transfer? get live =>
      transfers.where((t) => t.status == TransferStatus.running).firstOrNull;

  TransferState copyWith({
    List<Transfer>? transfers,
    List<PickedFile>? queued,
  }) => TransferState(
    transfers: transfers ?? this.transfers,
    queued: queued ?? this.queued,
    notice: notice,
    noticeId: noticeId,
  );

  TransferState withNotice(String text) => TransferState(
    transfers: transfers,
    queued: queued,
    notice: text,
    noticeId: noticeId + 1,
  );
}

/// Telefon tarafı dosya aktarımı. Her bağlantıda yeni bir motor kurulur;
/// liste bağlantılar arasında korunur.
class TransferViewModel extends Notifier<TransferState> {
  static const _keep = 30;

  TransferEngine? _engine;

  /// Gönderilmek için kopyalanan geçici dosyalar; aktarım bitince silinir.
  final _temp = <String, File>{};

  RemoteViewModel get _remote => ref.read(remoteViewModelProvider.notifier);

  @override
  TransferState build() {
    final sub = _remote.incoming.listen((p) => _engine?.handle(p));
    ref.listen(remoteViewModelProvider.select((s) => s.phase), (_, phase) {
      if (phase == LinkPhase.connected) {
        _open();
      } else {
        _shut();
      }
    });
    ref.onDispose(() {
      sub.cancel();
      _shut();
    });
    if (ref.read(remoteViewModelProvider).phase == LinkPhase.connected) {
      _open();
    }
    return const TransferState();
  }

  void _open() {
    if (_engine != null) return;
    final e = _engine = TransferEngine(
      send: _remote.deliver,
      store: ref.read(fileStoreProvider),
    );
    e.changes.listen(_onChange);
    final waiting = state.queued;
    if (waiting.isNotEmpty) {
      state = state.copyWith(queued: const []);
      sendPicked(waiting);
    }
  }

  void _shut() {
    _engine?.close();
    _engine = null;
  }

  void _onChange(Transfer t) {
    final list = [...state.transfers];
    final at = list.indexWhere((o) => o.key == t.key);
    if (at < 0) {
      list.insert(0, t);
    } else {
      list[at] = t;
    }
    state = state.copyWith(
      transfers: list.length > _keep ? list.sublist(0, _keep) : list,
    );
    if (at < 0 && !t.outgoing) {
      state = state.withNotice('Dosya geliyor: ${t.name}');
    }
    if (t.active) return;
    _temp.remove(t.key)?.delete().catchError((_) => File(''));
    if (!t.outgoing && t.status == TransferStatus.done) {
      HapticFeedback.lightImpact();
      state = state.withNotice('${t.name} İndirilenler/Köprü klasörüne geldi.');
    }
  }

  /// Sistem dosya seçicisinden seçip gönderir.
  Future<void> pickAndSend() async {
    if (_engine == null) {
      state = state.withNotice('Bilgisayara bağlı değil.');
      return;
    }
    final files = await AndroidFiles.pick();
    // Seçerken bağlantı kopmuş olabilir; o zaman sıraya girer.
    if (files.isNotEmpty) await sendPicked(files);
  }

  /// Seçilen ya da paylaşılan dosyalar; bağlı değilse bağlanınca gider.
  Future<void> sendPicked(List<PickedFile> files) async {
    final e = _engine;
    if (e == null) {
      state = state
          .copyWith(queued: [...state.queued, ...files])
          .withNotice('Bağlanınca bilgisayara gönderilecek.');
      return;
    }
    for (final f in files) {
      final file = File(f.path);
      final id = await e.sendFile(file, name: f.name);
      _temp['o$id'] = file;
    }
  }

  void cancel(Transfer t) => _engine?.cancel(t);

  Future<void> open(Transfer t) async {
    final where = t.location;
    if (where == null) return;
    if (!await AndroidFiles.open(where, t.name)) {
      state = state.withNotice('Bu dosyayı açacak uygulama yok.');
    }
  }

  /// Bitmiş aktarımları listeden kaldırır.
  void clearFinished() => state = state.copyWith(
    transfers: [
      for (final t in state.transfers)
        if (t.active) t,
    ],
  );
}

final transferViewModelProvider =
    NotifierProvider<TransferViewModel, TransferState>(TransferViewModel.new);

/// Aktar sekmesinde açık bölüm: 0 pano, 1 dosyalar.
class HubSection extends Notifier<int> {
  @override
  int build() => 0;
  void select(int i) => state = i;
}

final hubSectionProvider = NotifierProvider<HubSection, int>(HubSection.new);
