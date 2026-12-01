import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/services/connectivity_service.dart';
import 'write_tracker.dart';

enum SyncState {
  /// Her şey yolunda; gösterilecek bir şey yok.
  idle,
  offline,

  /// Bağlantı geldi, bekleyenler gönderiliyor.
  sending,

  /// Bekleyenler az önce gönderildi.
  synced,
}

/// Çevrimdışı çalışma ve eşitlenme durumu.
class SyncViewModel extends ChangeNotifier {
  SyncViewModel({
    required ConnectivityService connectivity,
    required this._sources,
  }) {
    _sub = connectivity.watchOnline().listen(
      (online) {
        _online = online;
        _update();
      },
      // Durum bilinmiyorsa bağlı sayılır; yazmalar yine de kaybolmaz.
      onError: (Object e) => debugPrint('Bağlantı durumu hatası: $e'),
    );
    for (final source in _sources) {
      source.addListener(_update);
    }
  }

  static const syncedFor = Duration(milliseconds: 2500);

  final List<PendingSource> _sources;
  late final StreamSubscription<bool> _sub;
  Timer? _hide;

  bool _online = true;
  bool get online => _online;

  SyncState _state = SyncState.idle;
  SyncState get state => _state;

  int _pending = 0;

  /// Sunucuya henüz ulaşmamış değişiklik sayısı.
  int get pending => _pending;

  void _update() {
    final pending = _sources.fold(0, (sum, s) => sum + s.pendingCount);
    final next = !_online
        ? SyncState.offline
        : switch (_state) {
            SyncState.offline || SyncState.sending =>
              pending > 0
                  ? SyncState.sending
                  : _state == SyncState.sending
                  ? SyncState.synced
                  : SyncState.idle,
            // Çevrimiçi yazmalar anlıktır; yazı yanıp sönmesin.
            final current => current,
          };
    if (next == _state && pending == _pending) return;
    if (next != _state) {
      _hide?.cancel();
      if (next == SyncState.synced) {
        _hide = Timer(syncedFor, () {
          _state = SyncState.idle;
          notifyListeners();
        });
      }
    }
    _state = next;
    _pending = pending;
    notifyListeners();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _sub.cancel();
    for (final source in _sources) {
      source.removeListener(_update);
    }
    super.dispose();
  }
}
