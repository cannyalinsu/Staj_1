import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/items_repository.dart';
import '../../../../domain/models/list_item.dart';

/// Evin ortak listeleri; herkesin değişikliği anında gelir.
class ListsViewModel extends ChangeNotifier {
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
            _setError('Listeler yüklenemedi. Uygulamayı yeniden aç.');
          },
        );
  }

  static const maxText = 80;

  final ItemsRepository _items;
  final String _homeId;
  final String _userId;
  late final StreamSubscription<List<ListItem>> _sub;
  bool _disposed = false;

  /// Ekran açıldıktan sonra başkalarının eklediği maddeler.
  void Function(List<ListItem> items)? onRemoteItems;

  List<ListItem> _all = const [];

  bool _loaded = false;
  bool get loaded => _loaded;

  String? _error;
  String? get error => _error;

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
    _error = null;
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

  // Beklenmez: çevrimdışıyken onay gelmez ama yazma yerelde görünür.
  void _write(Future<void> work) {
    unawaited(
      work.catchError((Object e) {
        debugPrint('Yazma hatası: $e');
        _setError('Son değişiklik kaydedilemedi.');
      }),
    );
  }

  void _setError(String message) {
    if (_disposed) return;
    _error = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    super.dispose();
  }
}
