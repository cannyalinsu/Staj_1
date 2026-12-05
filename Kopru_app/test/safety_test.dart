import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/domain/file_names.dart';
import 'package:kopru/domain/text_safety.dart';

/// Testte "şifreleme": baytları ters çevirir, başına işaret koyar.
class _FakeVault implements SeedVault {
  @override
  List<int> seal(List<int> seed) => [42, ...seed.reversed];

  @override
  List<int>? open(List<int> sealed) =>
      sealed.first == 42 ? sealed.skip(1).toList().reversed.toList() : null;
}

void main() {
  test('dosya adındaki yön çeviren karakter uzantıyı gizleyemez', () {
    expect(safeFileName('fatura\u202Efdp.exe'), 'faturafdp.exe');
    expect(safeFileName('a\u2066b.txt'), 'ab.txt');
  });

  test('cihaz adı temizlenir ve kısaltılır', () {
    expect(cleanDeviceName('Tel\u202Eefon\n'), 'Telefon');
    expect(cleanDeviceName('  '), 'Cihaz');
    expect(cleanDeviceName('x' * 100).length, 40);
  });

  test('kimlik kasayla şifrelenir, eski düz kayıt taşınır', () async {
    final dir = await Directory.systemTemp.createTemp('vault');
    final file = File('${dir.path}/identity.json');
    final plain = await Identity.loadOrCreate(file, 'PC');
    expect(await file.readAsString(), contains('"seed"'));

    final sealed = await Identity.loadOrCreate(file, 'PC', vault: _FakeVault());
    expect(sealed.publicKey, plain.publicKey);
    final text = await file.readAsString();
    expect(text, contains('"sealed"'));
    expect(text, isNot(contains('"seed"')));

    final again = await Identity.loadOrCreate(file, 'PC', vault: _FakeVault());
    expect(again.publicKey, plain.publicKey);
    await dir.delete(recursive: true);
  });
}
