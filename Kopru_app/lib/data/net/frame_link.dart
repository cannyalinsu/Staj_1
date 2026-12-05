import 'dart:async';
import 'dart:io';

/// Şifreli kanalın altındaki çerçeve taşıyıcısı: doğrudan WebSocket ya da
/// aracı sunucu üstünden giden bağlantı.
abstract interface class FrameLink {
  /// Gelen çerçeveler (metin ya da bayt); tek dinleyici.
  Stream<Object?> get frames;
  void add(Object data);
  Future<void> close();
}

class WebSocketLink implements FrameLink {
  WebSocketLink(this._ws);
  final WebSocket _ws;

  @override
  Stream<Object?> get frames => _ws;

  @override
  void add(Object data) => _ws.add(data);

  @override
  Future<void> close() => _ws.close().catchError((_) {});
}
