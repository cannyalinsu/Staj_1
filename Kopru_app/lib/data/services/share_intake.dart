import 'dart:io';

import 'package:flutter/services.dart';

/// Android paylaş menüsünden Köprü'ye gelen metin (MainActivity.kt).
class ShareIntake {
  static const _channel = MethodChannel('kopru/share');

  /// Uygulama paylaşımla açıldıysa o metni de hemen verir.
  static void listen(void Function(String text) onText) {
    if (!Platform.isAndroid) return;
    Future<void> take() async {
      final text = await _channel.invokeMethod<String>('take');
      if (text != null && text.isNotEmpty) onText(text);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') await take();
    });
    take();
  }

  static void stop() {
    if (Platform.isAndroid) _channel.setMethodCallHandler(null);
  }
}
