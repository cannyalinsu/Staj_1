import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/models/paired_device.dart';

/// Eşleşmiş cihazları JSON dosyasında tutar.
class DeviceRepository {
  DeviceRepository(this._file);

  final File _file;
  List<PairedDevice>? _cache;
  final _changes = StreamController<List<PairedDevice>>.broadcast();
  Future<void> _tail = Future.value();

  Stream<List<PairedDevice>> get changes => _changes.stream;

  Future<List<PairedDevice>> all() async {
    if (_cache != null) return _cache!;
    try {
      final list = jsonDecode(await _file.readAsString()) as List;
      _cache = [
        for (final m in list) PairedDevice.fromJson(m as Map<String, Object?>),
      ];
    } on Object {
      _cache = [];
    }
    return _cache!;
  }

  Future<PairedDevice?> find(String id) async {
    for (final d in await all()) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<void> save(PairedDevice device) => _write((list) {
    final i = list.indexWhere((d) => d.id == device.id);
    i < 0 ? list.add(device) : list[i] = device;
  });

  Future<void> remove(String id) =>
      _write((list) => list.removeWhere((d) => d.id == id));

  /// Yazmalar sıraya girer; aynı anda iki kayıt birbirini ezmez.
  Future<void> _write(void Function(List<PairedDevice>) change) {
    final next = _tail.then((_) async {
      final list = [...await all()];
      change(list);
      list.sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
      _cache = list;
      await _file.parent.create(recursive: true);
      await _file.writeAsString(jsonEncode([for (final d in list) d.toJson()]));
      _changes.add(list);
    });
    _tail = next.catchError((_) {});
    return next;
  }
}
