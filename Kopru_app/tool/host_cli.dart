// Bilgisayar tarafını arayüzsüz çalıştırır (Windows derlemesi olmadan test).
// Kullanım: dart run tool/host_cli.dart [--yes]
// --yes: elle kodla gelen eşleşmeleri sormadan onaylar.
// --dry: fare/klavye olaylarını uygulamaz, yalnız yazdırır.
// --yes ile çalışırken her satır bir dosya yolu: o dosya telefona gönderilir.
// Gelen dosyalar %TEMP%/kopru_cli/received klasörüne yazılır.
import 'dart:convert';
import 'dart:io';

import 'package:kopru/data/clipboard/clipboard_sync.dart';
import 'package:kopru/data/clipboard/windows_clipboard.dart';
import 'package:kopru/data/input/input_dispatcher.dart';
import 'package:kopru/data/input/windows_input_sink.dart';

import 'package:kopru/data/crypto/identity.dart';
import 'package:kopru/data/net/host_server.dart';
import 'package:kopru/data/repositories/device_repository.dart';
import 'package:kopru/data/services/windows_notifier.dart';
import 'package:kopru/data/transfer/file_store.dart';
import 'package:kopru/data/transfer/transfer_engine.dart';
import 'package:kopru/domain/file_names.dart';
import 'package:kopru/domain/models/transfer.dart';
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
  TransferEngine? files;
  HostSession? current;
  final toast = WindowsNotifier();
  final notices = <String>[];
  if (args.contains('--yes')) {
    // "medya toggle|next|prev", "kapat" (son bildirimi) ya da dosya yolu.
    stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
      final path = l.trim().replaceAll('"', '');
      if (path.isEmpty) return;
      if (path.startsWith('medya ')) {
        current?.channel.send(PhoneMediaCommand(path.substring(6)));
        return;
      }
      if (path == 'kapat' && notices.isNotEmpty) {
        current?.channel.send(NotificationDismiss(notices.removeLast()));
        return;
      }
      final f = File(path);
      if (files == null || !f.existsSync()) {
        stdout.writeln('Gönderilemedi: $path');
      } else {
        files!.sendFile(f);
      }
    });
  }
  server.sessions.listen((s) {
    current = s;
    stdout.writeln('Bağlandı: ${s.device.name}');
    final input = InputDispatcher(WindowsInputSink());
    final clip = ClipboardSync(
      WindowsClipboard(),
      send: (t) => s.channel.send(ClipboardUpdate(t)),
      onChange: (t, {required incoming}) =>
          stdout.writeln('Pano ${incoming ? '<-' : '->'} ${t.length} karakter'),
    )..start();
    final engine = files = TransferEngine(
      send: s.channel.send,
      store: DirectoryFileStore(Directory('${dir.path}/received')),
    );
    engine.changes.listen((t) {
      if (t.active) return;
      final rate = t.speed();
      stdout.writeln(
        'Dosya ${t.outgoing ? '->' : '<-'} ${t.name} ${fileSize(t.size)} '
        '${t.status.name}${rate == null ? '' : ' ${fileSize(rate.round())}/s'}'
        '${t.error == null ? '' : ' (${t.error})'}'
        '${t.status == TransferStatus.done && !t.outgoing ? ' ${t.location}' : ''}',
      );
    });
    s.channel.done.then((_) {
      clip.stop();
      engine.close();
    });
    s.channel.packets.listen((p) {
      if (p is Ping || p is Pong) return;
      if (engine.handle(p)) return;
      if (p is NotificationPosted) {
        notices.add(p.key);
        stdout.writeln(
          'Bildirim: ${p.app} · ${p.title}: ${p.text}'
          '${p.icon == null ? '' : ' (simge ${p.icon!.length})'}',
        );
        toast.show('${p.app} · ${p.title}', p.text);
        return;
      }
      if (p is NotificationRemoved) {
        notices.remove(p.key);
        stdout.writeln('Bildirim kapandı');
        return;
      }
      if (p is PhoneMedia) {
        stdout.writeln(
          p.title == null
              ? 'Telefon medyası: yok'
              : 'Telefon medyası: ${p.app}: ${p.title} - ${p.artist} '
                    '${p.playing ? 'çalıyor' : 'duraklatıldı'}',
        );
        return;
      }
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
  // Komut satırında eşleşme hep açık (yalnız deneme için).
  server.openPairing(duration: null);
  final invite = await server.invite();
  stdout
    ..writeln('Port ${server.boundPort}, adresler ${invite.addresses}')
    ..writeln('Kod: ${server.secret.code}')
    ..writeln('Davet: ${invite.toUri()}');
}
