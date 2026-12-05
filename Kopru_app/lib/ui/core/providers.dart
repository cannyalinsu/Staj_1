import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:path_provider/path_provider.dart';

import '../../data/clipboard/system_clipboard.dart';
import '../../data/clipboard/windows_clipboard.dart';
import '../../data/crypto/identity.dart';
import '../../data/crypto/windows_seed_vault.dart';
import '../../data/input/input_sink.dart';
import '../../data/input/windows_input_sink.dart';
import '../../data/net/relay.dart';
import '../../data/screen/screen_source.dart';
import '../../data/screen/windows_screen_source.dart';
import '../../data/repositories/device_repository.dart';
import '../../data/services/android_files.dart';
import '../../data/services/windows_files.dart';
import '../../data/transfer/file_store.dart';

/// İnternetteki aracı sunucu; yoksa null (yalnız aynı ağ).
final relayProvider = Provider<Relay?>((ref) => Relay.standard);

/// main() içinde [bootstrap] ile doldurulur.
final identityProvider = Provider<Identity>(
  (ref) => throw UnimplementedError('bootstrap çağrılmadı'),
);

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => throw UnimplementedError('bootstrap çağrılmadı'),
);

/// Ayar dosyalarının klasörü.
final appDirProvider = Provider<Directory>(
  (ref) => throw UnimplementedError('bootstrap çağrılmadı'),
);

final fileStoreProvider = Provider<FileStore>(
  (ref) => throw UnimplementedError('bootstrap çağrılmadı'),
);

/// Telefondan gelen fare/klavye olaylarını uygulayan taraf.
final inputSinkProvider = Provider<InputSink>(
  (ref) => Platform.isWindows ? WindowsInputSink() : const NoopInputSink(),
);

/// Ekran yansıtma kaynağı (yalnız Windows).
final screenSourceProvider = Provider<ScreenSource?>((ref) {
  if (!Platform.isWindows) return null;
  final source = WindowsScreenSource();
  ref.onDispose(source.dispose);
  return source;
});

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
    // Android'de uygulama klasörü zaten korumalı ve yedeğe girmez.
    vault: Platform.isWindows ? WindowsSeedVault() : null,
  );
  return [
    identityProvider.overrideWithValue(identity),
    appDirProvider.overrideWithValue(dir),
    fileStoreProvider.overrideWithValue(await _fileStore()),
    deviceRepositoryProvider.overrideWithValue(
      DeviceRepository(File('${dir.path}/devices.json')),
    ),
  ];
}

/// Gelen dosyaların yeri. Önceki açılıştan kalan yarım dosyalar silinir.
Future<FileStore> _fileStore() async {
  if (Platform.isAndroid) {
    final cache = await getTemporaryDirectory();
    // Yarım gelenler geçici. Gönderilmek için kopyalananları (outgoing)
    // MainActivity siler: paylaşımla açılışta kopyalama bununla yarışmasın.
    try {
      await Directory('${cache.path}/incoming').delete(recursive: true);
    } on FileSystemException {
      // Zaten yok.
    }
    return DirectoryFileStore(
      Directory('${cache.path}/incoming'),
      publish: AndroidFiles.publish,
    );
  }
  final inbox = WindowsFiles.inbox;
  if (await inbox.exists()) {
    await for (final e in inbox.list()) {
      if (e is File && e.path.endsWith('.part')) {
        await e.delete().catchError((_) => e);
      }
    }
  }
  return DirectoryFileStore(inbox, onSaved: WindowsFiles.markFromInternet);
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
