import 'dart:io';

import 'package:flutter/services.dart';

/// Android ses tuşlarını yakalar (MainActivity.kt). Açıkken tuşlar sesi
/// değiştirmez, yalnız [listen] ile verilen fonksiyonu çağırır.
class VolumeKeys {
  static const _channel = MethodChannel('kopru/device');

  /// [onPress] true: ses yukarı, false: ses aşağı.
  static Future<void> listen(void Function(bool up) onPress) async {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'volume') onPress(call.arguments == 'up');
    });
    await _channel.invokeMethod('volumeKeys', true);
  }

  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(null);
    await _channel.invokeMethod('volumeKeys', false);
  }
}
