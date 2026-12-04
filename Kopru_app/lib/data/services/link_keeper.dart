import 'dart:io';

import 'package:flutter/services.dart';

/// Android ön plan hizmeti (KopruLinkService.kt): bağlıyken uygulama arka
/// planda kapanmaz, bildirimde durum ve "Bağlantıyı kes" görünür.
class LinkKeeper {
  LinkKeeper({required void Function() onDisconnect}) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'disconnect') onDisconnect();
    });
  }

  static const _channel = MethodChannel('kopru/link');
  String? _shown;

  /// Bildirimi gösterir ya da günceller; aynı metinse bir şey yapmaz.
  void show(String title, String text) {
    final key = '$title\n$text';
    if (!Platform.isAndroid || _shown == key) return;
    _shown = key;
    _channel.invokeMethod('show', {'title': title, 'text': text});
  }

  void hide() {
    if (!Platform.isAndroid || _shown == null) return;
    _shown = null;
    _channel.invokeMethod('hide');
  }

  void dispose() {
    hide();
    if (Platform.isAndroid) _channel.setMethodCallHandler(null);
  }
}
