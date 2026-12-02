import 'package:flutter/services.dart';

import '../../domain/models/ar_frame.dart';

/// Açık olan AR ölçüm görünümüyle konuşur (ArMeasureView.kt).
class ArMeasureService {
  static const viewType = 'oda_plani/ar_view';
  static const _methods = MethodChannel('oda_plani/ar_measure');
  static const _events = EventChannel('oda_plani/ar_events');

  /// Görünüm oluşturulduktan sonra dinlenmeli; hata kodu PlatformException.code.
  Stream<ArFrame> frames(double pixelRatio) => _events
      .receiveBroadcastStream()
      .map((e) => ArFrame.fromMap(e as Map<Object?, Object?>, pixelRatio));

  Future<bool> addPoint() async =>
      await _methods.invokeMethod<bool>('addPoint') ?? false;

  Future<void> undo() => _methods.invokeMethod('undo');

  Future<void> reset() => _methods.invokeMethod('reset');
}
