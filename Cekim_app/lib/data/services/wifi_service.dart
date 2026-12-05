import 'dart:async';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Bağlı Wi-Fi ağının anlık durumu.
class WifiReading {
  const WifiReading({
    required this.enabled,
    required this.connected,
    this.rssi,
    this.linkSpeed,
    this.frequency,
    this.ssid,
  });

  const WifiReading.off() : this(enabled: false, connected: false);

  final bool enabled;
  final bool connected;
  final int? rssi;
  final int? linkSpeed;
  final int? frequency;
  final String? ssid;
}

class WifiService {
  static const _channel = MethodChannel('cekim/wifi');

  Future<WifiReading> read() async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('read');
      if (m == null) return const WifiReading.off();
      return WifiReading(
        enabled: m['enabled'] as bool? ?? false,
        connected: m['connected'] as bool? ?? false,
        rssi: m['rssi'] as int?,
        linkSpeed: m['linkSpeed'] as int?,
        frequency: m['frequency'] as int?,
        ssid: m['ssid'] as String?,
      );
    } on PlatformException {
      return const WifiReading.off();
    } on MissingPluginException {
      return const WifiReading.off();
    }
  }

  /// Ağ adını göstermek için Android konum izni ister. Reddedilirse
  /// ölçüm yine çalışır, yalnız ad görünmez.
  Future<void> askForName() async {
    _offered = true;
    try {
      await Permission.locationWhenInUse.request();
    } catch (_) {}
  }

  /// Bu oturumda açıklama gösterildi mi (kabul ya da ret fark etmez).
  bool _offered = false;

  void declineName() => _offered = true;

  /// Açıklama ekranı gösterilmeli mi: izin yok, kalıcı reddedilmemiş ve bu
  /// oturumda henüz sorulmamış.
  Future<bool> shouldOfferName() async {
    if (_offered) return false;
    try {
      final status = await Permission.locationWhenInUse.status;
      return !status.isGranted && !status.isPermanentlyDenied && !status.isRestricted;
    } catch (_) {
      return false;
    }
  }
}
