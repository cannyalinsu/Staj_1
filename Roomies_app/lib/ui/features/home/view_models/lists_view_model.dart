import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/items_repository.dart';
import '../../../../domain/models/list_item.dart';
import 'write_tracker.dart';

/// Evin ortak listeleri; herkesin değişikliği anında gelir.
class ListsViewModel extends ChangeNotifier implements PendingSource {
  ListsViewModel({
    required this._items,
    required this._homeId,
    required this._userId,
  }) {
    _sub = _items
        .watchItems(_homeId)
        .listen(
          _onItems,
          onError: (Object e) {
            debugPrint('Liste hatası: $e');
            _loadError = 'Listeler yüklenemedi. Uygulamayı yeniden aç.';
            notifyListeners();
          },
        );
  }

  static const maxText = 80;

  final ItemsRepository _items;
  final String _homeId;
  final String _userId;
  late final StreamSubscription<List<ListItem>> _sub;

  /// Ekran açıldıktan sonra başkalarının eklediği maddeler.
  void Function(List<ListItem> items)? onRemoteItems;

  List<ListItem> _all = const [];

  bool _loaded = false;
  bool get loaded => _loaded;

  late final _writes = WriteTracker(
    errorText: 'Son değişiklik kaydedilemedi.',
    onChange: notifyListeners,
  );

  /// Sunucuya ulaşmamış değişiklikler. Uygulama yeniden açıldıysa yazma
  /// beklenmez ama kayıt hâlâ bekliyor görünür; büyük olan doğrudur.
  @override
  int get pendingCount =>
      max(_writes.inFlight, _all.where((i) => i.pending).length);

  String? _loadError;
  String? get error => _writes.error ?? _loadError;

  /// Ekran açıkken başkasının eklediği maddeler; bir kez vurgulanır.
  final Set<String> _fresh = {};
  bool isFresh(ListItem item) => _fresh.contains(item.id);

  List<ListItem> open(ListKind list) =>
      _all.where((i) => i.list == list && !i.done).toList();

  List<ListItem> done(ListKind list) =>
      _all.where((i) => i.list == list && i.done).toList();

  void _onItems(List<ListItem> items) {
    if (_loaded) {
      final known = {for (final i in _all) i.id};
      final added = [
        for (final i in items)
          if (!known.contains(i.id) && i.createdBy != _userId) i,
      ];
      _fresh.addAll(added.map((i) => i.id));
      if (added.isNotEmpty) onRemoteItems?.call(added);
    }
    _all = items;
    _loaded = true;
    _loadError = null;
    notifyListeners();
  }

  /// Boşsa eklemez ve `false` döner.
  bool add(ListKind list, String text) {
    final clean = text.trim();
    if (clean.isEmpty) return false;
    _write(_items.add(_homeId, _userId, list, clean));
    return true;
  }

  void toggle(ListItem item) =>
      _write(_items.setDone(_homeId, item, item.done ? null : _userId));

  void clearDone(ListKind list) => _write(_items.delete(_homeId, done(list)));

  void delete(ListItem item) => _write(_items.delete(_homeId, [item]));

  void _write(Future<void> work) => _writes.run(work);

  @override
  void dispose() {
    _writes.dispose();
    _sub.cancel();
    super.dispose();
  }
}
