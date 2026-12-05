import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/plan_repository.dart';
import '../../../../data/services/wifi_service.dart';
import '../../../../domain/heat_field.dart';
import '../../../../domain/models/plan.dart';

class MeasureResult {
  const MeasureResult(this.rssi, this.room);
  final double rssi;
  final Room? room;
}

class MeasureViewModel extends ChangeNotifier {
  MeasureViewModel(
    this._repo,
    this._wifi,
    this.planId, {
    this.readsPerPoint = 5,
    this.readGap = const Duration(milliseconds: 500),
    this.livePeriod = const Duration(seconds: 1),
  });

  final PlanRepository _repo;
  final WifiService _wifi;
  final int planId;
  final int readsPerPoint;
  final Duration readGap;
  final Duration livePeriod;

  Plan? plan;
  HeatField? field;
  WifiReading? live;
  Offset? pending;
  double progress = 0;
  MeasureResult? result;

  /// Kısa uyarı (Wi-Fi yok vb.); ekran gösterip temizler.
  String? notice;

  Timer? _timer;
  bool _disposed = false;

  bool get busy => pending != null;

  Future<void> load() async {
    plan = await _repo.plan(planId);
    if (plan != null) field = HeatField(plan!);
    _notify();
    await _poll();
    _timer = Timer.periodic(livePeriod, (_) => _poll());
  }

  Future<void> _poll() async {
    if (busy) return;
    live = await _wifi.read();
    _notify();
  }

  int get measuredRooms => plan == null ? 0 : plan!.rooms.where((r) => plan!.samplesIn(r).isNotEmpty).length;

  Room? get nextRoom => plan?.rooms.where((r) => plan!.samplesIn(r).isEmpty).firstOrNull;

  Future<void> measureAt(Offset m) async {
    if (busy || result != null || plan == null) return;
    if (live != null && !live!.connected) {
      notice = live!.enabled ? 'Bir Wi-Fi ağına bağlan, sonra ölç.' : 'Wi-Fi kapalı. Açıp ağa bağlan.';
      _notify();
      return;
    }
    pending = m;
    progress = 0;
    _notify();
    final values = <int>[];
    WifiReading? last;
    for (var i = 0; i < readsPerPoint; i++) {
      final r = await _wifi.read();
      if (_disposed) return;
      if (r.connected && r.rssi != null) {
        values.add(r.rssi!);
        last = r;
      }
      progress = (i + 1) / readsPerPoint;
      _notify();
      if (i < readsPerPoint - 1) await Future<void>.delayed(readGap);
      if (_disposed) return;
    }
    pending = null;
    if (values.isEmpty) {
      notice = 'Sinyal okunamadı. Wi-Fi bağlantını kontrol et.';
      _notify();
      return;
    }
    final avg = values.reduce((a, b) => a + b) / values.length;
    final saved = await _repo.addSample(
      planId,
      Sample(
        x: m.dx,
        y: m.dy,
        rssi: avg,
        linkSpeed: last?.linkSpeed,
        frequency: last?.frequency,
        createdAt: DateTime.now(),
      ),
    );
    if (_disposed) return;
    plan = plan!.copyWith(samples: [...plan!.samples, saved]);
    field = HeatField(plan!);
    live = last;
    result = MeasureResult(avg, plan!.roomAt(m.dx, m.dy));
    _notify();
  }

  void dismissResult() {
    result = null;
    _notify();
  }

  void clearNotice() => notice = null;

  Future<void> undo() async {
    final last = plan?.samples.lastOrNull;
    if (last?.id == null || busy) return;
    await _repo.deleteSample(planId, last!.id!);
    plan = plan!.copyWith(samples: [...plan!.samples]..removeLast());
    field = HeatField(plan!);
    result = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
