import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/chores_repository.dart';
import '../../../../domain/models/chore.dart';
import '../../../../domain/models/home.dart';
import 'write_tracker.dart';

/// Ev işleri: sıra, son gün ve geçmiş.
class ChoresViewModel extends ChangeNotifier implements PendingSource {
  ChoresViewModel({
    required this._chores,
    required this._homeId,
    required this._userId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    void fail(Object e) {
      debugPrint('Ev işi hatası: $e');
      _loadError = 'Ev işleri yüklenemedi. Uygulamayı yeniden aç.';
      notifyListeners();
    }

    _choreSub = _chores.watchChores(_homeId).listen(_onChores, onError: fail);
    _logSub = _chores
        .watchLog(_homeId, _now().subtract(const Duration(days: logDays)))
        .listen((log) {
          _log = log;
          notifyListeners();
        }, onError: fail);
  }

  static const maxTitle = 60;
  static const logDays = 30;

  final ChoresRepository _chores;
  final String _homeId;
  final String _userId;
  final DateTime Function() _now;
  late final StreamSubscription<List<Chore>> _choreSub;
  late final StreamSubscription<List<ChoreLog>> _logSub;

  /// Sıra, başkasının işlemiyle bana geçti.
  void Function(Chore chore)? onTurnToMe;

  /// Benim geri aldığım işler; sıra bana dönse de haber verilmez.
  final Set<String> _undone = {};

  List<Chore> _all = const [];
  List<Chore> get chores => _all;

  List<ChoreLog> _log = const [];
  List<ChoreLog> get log => _log;

  bool _loaded = false;
  bool get loaded => _loaded;

  late final _writes = WriteTracker(
    errorText:
        'Son değişiklik kaydedilemedi. Başkası senden önce yapmış olabilir.',
    onChange: notifyListeners,
  );

  /// Sunucuya ulaşmamış değişiklikler. Uygulama yeniden açıldıysa yazma
  /// beklenmez ama kayıt hâlâ bekliyor görünür; büyük olan doğrudur.
  @override
  int get pendingCount =>
      max(_writes.inFlight, _all.where((c) => c.pending).length);

  String? _loadError;
  String? get error => _writes.error ?? _loadError;

  String get _today => Day.of(_now());

  /// Son güne kalan gün; negatifse gecikmiş.
  int daysLeft(Chore chore) => Day.between(_today, chore.due);

  /// Bir işin yapıldığı gün: 0 bugün, 1 dün...
  int daysAgo(ChoreLog entry) => Day.between(Day.of(entry.doneAt), _today);

  /// Sıradaki kişi evden ayrıldıysa sıra ilk üyeye geçer.
  Member turnOf(Chore chore, Home home) => home.members.firstWhere(
    (m) => m.id == chore.turn,
    orElse: () => home.members.first,
  );

  bool isMine(Chore chore, Home home) => turnOf(chore, home).id == _userId;

  /// Bugün veya daha önce bitmesi gereken, sırası bende olan işler.
  int waitingForMe(Home home) =>
      _all.where((c) => isMine(c, home) && daysLeft(c) <= 0).length;

  int doneCount(String memberId) =>
      _log.where((e) => e.doneBy == memberId).length;

  void _onChores(List<Chore> chores) {
    final mine = <Chore>[];
    if (_loaded) {
      final old = {for (final c in _all) c.id: c};
      for (final c in chores) {
        final before = old[c.id];
        if (before != null && before.round == c.round) continue;
        if (_undone.remove(c.id) || c.turn != _userId) continue;
        final isNews = before == null
            ? c.createdBy != _userId
            : before.turn != _userId;
        if (isNews) mine.add(c);
      }
    }
    _all = [...chores]..sort((a, b) => a.due.compareTo(b.due));
    _loaded = true;
    _loadError = null;
    notifyListeners();
    for (final c in mine) {
      onTurnToMe?.call(c);
    }
  }

  /// Başlık boşsa eklemez ve `false` döner.
  bool add({
    required String title,
    required int everyDays,
    required String turn,
  }) {
    final clean = title.trim();
    if (clean.isEmpty) return false;
    _write(
      _chores.add(
        _homeId,
        _userId,
        title: clean,
        everyDays: everyDays,
        turn: turn,
        due: _today,
      ),
    );
    return true;
  }

  /// İşi kim yaparsa yapsın sıra, sıradaki kişiden sonrakine geçer.
  void complete(Chore chore, Home home) {
    final at = home.members.indexOf(turnOf(chore, home));
    final next = home.members[(at + 1) % home.members.length];
    _write(
      _chores.complete(
        _homeId,
        _userId,
        chore,
        nextTurn: next.id,
        nextDue: Day.add(_today, chore.everyDays),
      ),
    );
  }

  void undo(Chore chore, Home home) {
    _undone.add(chore.id);
    _write(
      _chores.undoComplete(
        _homeId,
        Chore(
          id: chore.id,
          title: chore.title,
          everyDays: chore.everyDays,
          turn: turnOf(chore, home).id,
          due: chore.due,
          round: chore.round,
        ),
      ),
    );
  }

  void delete(Chore chore) => _write(_chores.delete(_homeId, chore));

  void _write(Future<void> work) => _writes.run(work);

  @override
  void dispose() {
    _writes.dispose();
    _choreSub.cancel();
    _logSub.cancel();
    super.dispose();
  }
}
