// Bilgisayar tarafını arayüzsüz çalıştırır (Windows derlemesi olmadan test).
// Kullanım: dart run tool/host_cli.dart [--yes]
// --yes: elle kodla gelen eşleşmeleri sormadan onaylar.
// --dry: fare/klavye olaylarını uygulamaz, yalnız yazdırır.
import 'dart:io';

import 'package:kopru/data/clipboard/clipboard_sync.dart';
import 'package:kopru/data/clipboard/windows_clipboard.dart';
import 'package:kopru/data/input/input_dispatcher.dart';
import 'package:kopru/data/input/windows_input_sink.dart';

import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/data/net/host_server.dart';
import 'package:kopru/data/repositories/device_repository.dart';
import 'package:kopru/domain/protocol/packet.dart';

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
  final dry = args.contains('--dry');
  server.sessions.listen((s) {
    stdout.writeln('Bağlandı: ${s.device.name}');
    final input = InputDispatcher(WindowsInputSink());
    final clip = ClipboardSync(
      WindowsClipboard(),
      send: (t) => s.channel.send(ClipboardUpdate(t)),
      onChange: (t, {required incoming}) =>
          stdout.writeln('Pano ${incoming ? '<-' : '->'} ${t.length} karakter'),
    )..start();
    s.channel.done.then((_) => clip.stop());
    s.channel.packets.listen((p) {
      if (p is Ping || p is Pong) return;
      if (p is ClipboardUpdate) {
        clip.receive(p.text);
        return;
      }
      if (dry) {
        stdout.writeln('Giriş: ${p.toJson()}');
      } else {
        input.handle(p);
      }
    });
    s.channel.done.then((_) => stdout.writeln('Koptu: ${s.device.name}'));
  });
  final invite = await server.invite();
  stdout
    ..writeln('Port ${server.boundPort}, adresler ${invite.addresses}')
    ..writeln('Kod: ${server.secret.code}')
    ..writeln('Davet: ${invite.toUri()}');
}
