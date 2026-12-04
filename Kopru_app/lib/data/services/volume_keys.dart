import 'dart:io';

import 'package:flutter/services.dart';

/// Android ses tuşlarını yakalar (MainActivity.kt). Açıkken tuşlar sesi
/// değiştirmez, yalnız [listen] ile verilen fonksiyonu çağırır.
class VolumeKeys {
  static const _channel = MethodChannel('kopru/device');
  static Object? _owner;

  /// [onPress] true: ses yukarı, false: ses aşağı. Dönen değer [stop]'a
  /// verilir: sayfa değişirken yeni sayfanın dinlemesini eskisi kapatmasın.
  static Object listen(void Function(bool up) onPress) {
    final owner = _owner = Object();
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'volume') onPress(call.arguments == 'up');
      });
      _channel.invokeMethod('volumeKeys', true);
    }
    return owner;
  }

  static void stop(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(null);
    _channel.invokeMethod('volumeKeys', false);
  }
}
