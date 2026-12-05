import 'dart:io';

import 'package:flutter/services.dart';

/// Windows bildirim alanı simgesi (windows/runner/flutter_window.cpp).
/// Pencere kapatılınca Köprü tepside çalışmaya devam eder; simgeye
/// tıklamak pencereyi açar, sağ tık menüsünde Göster ve Çıkış var.
/// Telefon bildirimleri bu simgeden balon olarak çıkar.
class WindowsTray {
  WindowsTray._();

  static final instance = WindowsTray._();
  static const _channel = MethodChannel('kopru/tray');

  /// Pencere ilk kez tepsiye gizlendiğinde (bilgilendirme için).
  void Function()? onFirstHide;
  var _ready = false;

  Future<void> init() async {
    if (!Platform.isWindows) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'hidden') onFirstHide?.call();
    });
    _ready = await _channel.invokeMethod<bool>('init') ?? false;
  }

  /// Simgenin üzerine gelince görünen durum metni. [init] çağrılmadıysa
  /// (testler, komut satırı) bir şey yapmaz.
  Future<void> status(String text) async {
    if (_ready) await _channel.invokeMethod('tip', {'text': text});
  }

  /// Pencereyi tepsiden çıkarıp öne getirir.
  Future<void> show() async {
    if (_ready) await _channel.invokeMethod('show');
  }

  /// Windows bildirimi gösterir; simge yoksa false.
  Future<bool> balloon(String title, String body) async {
    if (!_ready) return false;
    return await _channel.invokeMethod<bool>('balloon', {
          'title': _cut(title, 63),
          'body': _cut(body, 255),
        }) ??
        false;
  }

  static String _cut(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max - 1)}…';
}
