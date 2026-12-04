import 'dart:io';

import 'package:flutter/services.dart';

/// Telefondaki bir bildirim (KopruNotificationListener.kt).
class PhoneNotice {
  const PhoneNotice({
    required this.key,
    required this.package,
    required this.app,
    required this.title,
    required this.text,
    required this.at,
    this.icon,
  });

  final String key;
  final String package;
  final String app;
  final String title;
  final String text;
  final int at;
  final Uint8List? icon;

  static PhoneNotice fromMap(Map<Object?, Object?> m) => PhoneNotice(
    key: m['key']! as String,
    package: m['pkg']! as String,
    app: m['app']! as String,
    title: m['title'] as String? ?? '',
    text: m['text'] as String? ?? '',
    at: (m['at'] as num?)?.toInt() ?? 0,
    icon: m['icon'] as Uint8List?,
  );
}

/// Telefonda çalan medya; [title] null ise yok.
class MediaInfo {
  const MediaInfo({this.app, this.title, this.artist, this.playing = false});
  final String? app;
  final String? title;
  final String? artist;
  final bool playing;

  static MediaInfo fromMap(Map<Object?, Object?>? m) => MediaInfo(
    app: m?['app'] as String?,
    title: m?['title'] as String?,
    artist: m?['artist'] as String?,
    playing: m?['playing'] == true,
  );
}

/// Android bildirim erişimi ve medya oturumları köprüsü.
class NotificationBridge {
  static const _channel = MethodChannel('kopru/notify');

  static void listen({
    required void Function(PhoneNotice n) onPosted,
    required void Function(String key) onRemoved,
    required void Function(MediaInfo m) onMedia,
  }) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      final a = call.arguments;
      switch (call.method) {
        case 'posted':
          onPosted(PhoneNotice.fromMap(a as Map<Object?, Object?>));
        case 'removed':
          onRemoved(a as String);
        case 'media':
          onMedia(MediaInfo.fromMap(a as Map<Object?, Object?>?));
      }
    });
  }

  static void stop() {
    if (Platform.isAndroid) _channel.setMethodCallHandler(null);
  }

  /// Kullanıcı Ayarlar'da bildirim erişimi verdi mi.
  static Future<bool> hasAccess() async =>
      Platform.isAndroid &&
      (await _channel.invokeMethod<bool>('access') ?? false);

  static Future<void> openSettings() => _channel.invokeMethod('openSettings');

  static Future<void> dismiss(String key) =>
      _channel.invokeMethod('dismiss', key);

  static Future<MediaInfo> media() async => MediaInfo.fromMap(
    await _channel.invokeMethod<Map<Object?, Object?>>('media'),
  );

  static Future<void> mediaCommand(String action) =>
      _channel.invokeMethod('mediaCommand', action);
}
