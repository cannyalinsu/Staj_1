import 'dart:io';

import 'package:flutter/services.dart';

/// Geçici klasöre kopyalanmış, gönderilecek dosya.
class PickedFile {
  const PickedFile(this.path, this.name);
  final String path;
  final String name;

  static List<PickedFile> listOf(Object? raw) => [
    for (final m in (raw as List? ?? const []).cast<Map<Object?, Object?>>())
      PickedFile(m['path']! as String, m['name']! as String),
  ];
}

/// Android dosya işleri (MainActivity.kt, KopruFiles.kt).
class AndroidFiles {
  static const _channel = MethodChannel('kopru/files');

  /// Sistem dosya seçicisi; vazgeçilirse boş liste.
  static Future<List<PickedFile>> pick() async =>
      PickedFile.listOf(await _channel.invokeMethod<List<Object?>>('pick'));

  /// Gelen dosyayı İndirilenler/Köprü'ye taşır; içerik adresini döner.
  static Future<String> publish(File file, String name) async => (await _channel
      .invokeMethod<String>('publish', {'path': file.path, 'name': name}))!;

  static Future<bool> open(String location, String name) async =>
      Platform.isAndroid &&
      (await _channel.invokeMethod<bool>('open', {
            'location': location,
            'name': name,
          }) ??
          false);
}
