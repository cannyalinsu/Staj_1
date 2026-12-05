import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'identity.dart';

/// DPAPI (CryptProtectData): kimlik tohumu Windows kullanıcı hesabına
/// bağlı şifrelenir. Dosyayı kopyalayan başka biri ya da başka bilgisayar
/// açamaz.
class WindowsSeedVault implements SeedVault {
  static const _uiForbidden = 0x1;

  @override
  List<int> seal(List<int> seed) {
    final out = _run(seed, protect: true);
    if (out == null) throw StateError('DPAPI şifreleyemedi');
    return out;
  }

  @override
  List<int>? open(List<int> sealed) => _run(sealed, protect: false);

  static List<int>? _run(List<int> data, {required bool protect}) {
    final input = calloc<CRYPT_INTEGER_BLOB>();
    final output = calloc<CRYPT_INTEGER_BLOB>();
    final bytes = calloc<Uint8>(data.length);
    try {
      bytes.asTypedList(data.length).setAll(0, data);
      input.ref
        ..cbData = data.length
        ..pbData = bytes;
      final ok = protect
          ? CryptProtectData(input, null, null, null, _uiForbidden, output)
          : CryptUnprotectData(input, null, null, null, _uiForbidden, output);
      if (!ok.value) return null;
      final result = Uint8List.fromList(
        output.ref.pbData.asTypedList(output.ref.cbData),
      );
      LocalFree(HLOCAL(output.ref.pbData.cast()));
      return result;
    } finally {
      // Düz tohum bellekte kalmasın.
      bytes.asTypedList(data.length).fillRange(0, data.length, 0);
      calloc
        ..free(bytes)
        ..free(input)
        ..free(output);
    }
  }
}
