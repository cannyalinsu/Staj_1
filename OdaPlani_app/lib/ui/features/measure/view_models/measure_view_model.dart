import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../domain/geometry.dart';
import '../../../../domain/models/ar_frame.dart';
import '../../../../domain/scan_tracker.dart';
import '../../../core/providers.dart';

/// Nişangâh ilk köşeye bu kadar yakınsa (m) yeni köşe odayı kapatır.
const closeDistance = 0.15;

enum CameraAccess { unknown, granted, denied }

class MeasureState {
  const MeasureState({
    this.camera = CameraAccess.unknown,
    this.frame,
    this.error,
    this.objects = const [],
  });

  final CameraAccess camera;
  final ArFrame? frame;
  final String? error;

  /// Taramada bulunan eşyalar (onaylanmamışlar dahil).
  final List<TrackedObject> objects;

  int get foundCount => objects.where((o) => o.confirmed).length;

  List<Vec2> get corners => frame?.corners ?? const [];

  /// Nişangâh → son köşe mesafesi (m).
  double? get liveDistance {
    final aim = frame?.aim;
    if (aim == null || corners.isEmpty) return null;
    return (aim - corners.last).length;
  }

  bool get nearStart {
    final aim = frame?.aim;
    return aim != null &&
        corners.length >= 3 &&
        (aim - corners.first).length < closeDistance;
  }

  MeasureState copyWith({
    CameraAccess? camera,
    ArFrame? frame,
    String? error,
    List<TrackedObject>? objects,
  }) => MeasureState(
    camera: camera ?? this.camera,
    frame: frame ?? this.frame,
    error: error ?? this.error,
    objects: objects ?? this.objects,
  );
}

class MeasureViewModel extends Notifier<MeasureState> {
  StreamSubscription<ArFrame>? _sub;
  final _tracker = ScanTracker();

  @override
  MeasureState build() {
    ref.onDispose(() => _sub?.cancel());
    _askCamera();
    return const MeasureState();
  }

  Future<void> _askCamera() async {
    final s = await Permission.camera.request();
    state = state.copyWith(
      camera: s.isGranted ? CameraAccess.granted : CameraAccess.denied,
    );
  }

  Future<void> openSettings() => openAppSettings();

  /// AR görünümü oluşunca çağrılır.
  void attach(double pixelRatio) {
    _sub?.cancel();
    _sub = ref
        .read(arMeasureServiceProvider)
        .frames(pixelRatio)
        .listen(
          _onFrame,
          onError: (Object e) => state = state.copyWith(
            error: e is PlatformException ? e.code : e.toString(),
          ),
        );
  }

  void _onFrame(ArFrame f) {
    if (f.detections.isEmpty) {
      state = state.copyWith(frame: f);
      return;
    }
    f.detections.forEach(_tracker.add);
    state = state.copyWith(frame: f, objects: [..._tracker.objects]);
  }

  /// Köşe ekler. Oda kapandıysa (ilk köşeye dönüldüyse) true döner.
  Future<bool> add() async {
    if (state.nearStart) return true;
    if (await ref.read(arMeasureServiceProvider).addPoint()) {
      HapticFeedback.selectionClick();
    }
    return false;
  }

  Future<void> undo() => ref.read(arMeasureServiceProvider).undo();

  Future<void> reset() => ref.read(arMeasureServiceProvider).reset();

  /// Odayı ve taramada bulunan eşyaları kaydeder. Önceki taramadan kalan,
  /// kullanıcının hiç dokunmadığı tahminler silinir.
  Future<void> save(int roomId) async {
    final raw = state.corners;
    final room = normalized(raw);
    final b = bounds(raw);
    await ref.read(roomRepositoryProvider).update(roomId, polygon: room);
    final furniture = ref.read(furnitureRepositoryProvider);
    await furniture.deleteDetected(roomId);
    for (final o in objectsInRoom(
      _tracker.objects,
      room,
      Vec2(b.minX, b.minY),
    )) {
      await furniture.add(
        roomId,
        o.kind,
        x: o.center.x,
        y: o.center.y,
        angle: o.angle,
        width: o.width,
        depth: o.depth,
        height: o.height,
        detected: true,
      );
    }
  }
}

final measureViewModelProvider =
    NotifierProvider.autoDispose<MeasureViewModel, MeasureState>(
      MeasureViewModel.new,
    );
