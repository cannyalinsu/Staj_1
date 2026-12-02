import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../domain/geometry.dart';
import '../../../../domain/models/ar_frame.dart';
import '../../../core/providers.dart';

/// Nişangâh ilk köşeye bu kadar yakınsa (m) yeni köşe odayı kapatır.
const closeDistance = 0.15;

enum CameraAccess { unknown, granted, denied }

class MeasureState {
  const MeasureState({
    this.camera = CameraAccess.unknown,
    this.frame,
    this.error,
  });

  final CameraAccess camera;
  final ArFrame? frame;
  final String? error;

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
  }) => MeasureState(
    camera: camera ?? this.camera,
    frame: frame ?? this.frame,
    error: error ?? this.error,
  );
}

class MeasureViewModel extends Notifier<MeasureState> {
  StreamSubscription<ArFrame>? _sub;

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
          (f) => state = state.copyWith(frame: f),
          onError: (Object e) => state = state.copyWith(
            error: e is PlatformException ? e.code : e.toString(),
          ),
        );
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

  Future<void> save(int roomId) => ref
      .read(roomRepositoryProvider)
      .update(roomId, polygon: normalized(state.corners));
}

final measureViewModelProvider =
    NotifierProvider.autoDispose<MeasureViewModel, MeasureState>(
      MeasureViewModel.new,
    );
