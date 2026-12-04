// Bilgisayar tarafını arayüzsüz çalıştırır (Windows derlemesi olmadan test).
// Kullanım: dart run tool/host_cli.dart [--yes]
// --yes: elle kodla gelen eşleşmeleri sormadan onaylar.
import 'dart:io';

import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/data/net/host_server.dart';
import 'package:kopru/data/repositories/device_repository.dart';

Future<void> main(List<String> args) async {
  final dir = Directory('${Directory.systemTemp.path}/kopru_cli');
  final identity = await Identity.loadOrCreate(
    File('${dir.path}/identity.json'),
    'Komut satırı',
  );
  final server = HostServer(
    identity: identity,
    devices: DeviceRepository(File('${dir.path}/devices.json')),
    confirm: (name, code) async {
      stdout.writeln('Eşleşme isteği: $name, doğrulama $code');
      if (args.contains('--yes')) return true;
      stdout.write('Onaylansın mı? (e/h) ');
      return stdin.readLineSync()?.trim().toLowerCase() == 'e';
    },
  );
  await server.start();
  server.secretChanges.listen((s) => stdout.writeln('Yeni kod: ${s.code}'));
  server.sessions.listen((s) {
    stdout.writeln('Bağlandı: ${s.device.name}');
    s.channel.done.then((_) => stdout.writeln('Koptu: ${s.device.name}'));
  });
  final invite = await server.invite();
  stdout
    ..writeln('Port ${server.boundPort}, adresler ${invite.addresses}')
    ..writeln('Kod: ${server.secret.code}')
    ..writeln('Davet: ${invite.toUri()}');
}
