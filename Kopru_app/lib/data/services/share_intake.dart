import 'dart:io';

import 'package:flutter/services.dart';

import 'android_files.dart';

/// Android paylaş menüsünden Köprü'ye gelen metin ya da dosyalar
/// (MainActivity.kt).
class ShareIntake {
  static const _channel = MethodChannel('kopru/share');

  /// Uygulama paylaşımla açıldıysa onu da hemen verir.
  static void listen({
    required void Function(String text) onText,
    required void Function(List<PickedFile> files) onFiles,
    void Function(int count)? onUnreadable,
  }) {
    if (!Platform.isAndroid) return;
    Future<void> take() async {
      final m = await _channel.invokeMethod<Map<Object?, Object?>>('take');
      final text = m?['text'] as String?;
      if (text != null && text.isNotEmpty) onText(text);
      final files = PickedFile.listOf(m?['files']);
      if (files.isNotEmpty) onFiles(files);
      final failed = (m?['failed'] as int?) ?? 0;
      if (failed > 0) onUnreadable?.call(failed);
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
