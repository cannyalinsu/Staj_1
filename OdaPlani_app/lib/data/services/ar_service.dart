import 'package:flutter/services.dart';

enum ArStatus { checking, ready, needsInstall, installing, unsupported }

/// Kotlin tarafındaki ARCore köprüsü (MainActivity.kt).
class ArService {
  static const _channel = MethodChannel('oda_plani/arcore');

  Future<ArStatus> availability() async {
    // ARCore ilk sorguda "geçici" dönebilir; kısa aralıklarla tekrar sor.
    for (var i = 0; i < 10; i++) {
      final s = _parse(await _channel.invokeMethod<String>('availability'));
      if (s != ArStatus.checking) return s;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return ArStatus.unsupported;
  }

  Future<ArStatus> requestInstall() async =>
      _parse(await _channel.invokeMethod<String>('requestInstall'));

  ArStatus _parse(String? v) => ArStatus.values.firstWhere(
        (s) => s.name == v,
        orElse: () => ArStatus.unsupported,
      );
}
