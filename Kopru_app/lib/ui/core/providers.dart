import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:path_provider/path_provider.dart';

import '../../data/clipboard/system_clipboard.dart';
import '../../data/clipboard/windows_clipboard.dart';
import '../../data/crypto/identity.dart';
import '../../data/input/input_sink.dart';
import '../../data/input/windows_input_sink.dart';
import '../../data/repositories/device_repository.dart';

/// main() içinde [bootstrap] ile doldurulur.
final identityProvider = Provider<Identity>(
  (ref) => throw UnimplementedError('bootstrap çağrılmadı'),
);

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => throw UnimplementedError('bootstrap çağrılmadı'),
);

/// Telefondan gelen fare/klavye olaylarını uygulayan taraf.
final inputSinkProvider = Provider<InputSink>(
  (ref) => Platform.isWindows ? WindowsInputSink() : const NoopInputSink(),
);

/// Bilgisayar panosu (yalnız sunucu tarafı).
final systemClipboardProvider = Provider<SystemClipboard>(
  (ref) => Platform.isWindows ? WindowsClipboard() : const NoClipboard(),
);

/// Bu cihaz bilgisayar mı (sunucu) yoksa telefon mu (kumanda)?
final isHostProvider = Provider<bool>((ref) => !Platform.isAndroid);

/// Kimliği ve cihaz kayıtlarını yükler; ProviderScope'a verilecek
/// değerleri döner.
Future<List<Override>> bootstrap() async {
  final dir = await getApplicationSupportDirectory();
  final identity = await Identity.loadOrCreate(
    File('${dir.path}/identity.json'),
    await _deviceName(),
  );
  return [
    identityProvider.overrideWithValue(identity),
    deviceRepositoryProvider.overrideWithValue(
      DeviceRepository(File('${dir.path}/devices.json')),
    ),
  ];
}

Future<String> _deviceName() async {
  if (Platform.isAndroid) {
    try {
      final n = await const MethodChannel('kopru/device')
          .invokeMethod<String>('name');
      if (n != null && n.trim().isNotEmpty) return n.trim();
    } on PlatformException {
      // Ad alınamazsa genel ad.
    }
    return 'Android telefon';
  }
  return Platform.environment['COMPUTERNAME'] ?? Platform.localHostname;
}
