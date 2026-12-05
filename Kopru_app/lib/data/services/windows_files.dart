import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Windows dosya işleri: seçme penceresi, gelenler klasörü, açma.
class WindowsFiles {
  /// Gelen dosyaya "internetten geldi" işareti (Mark-of-the-Web): açılan
  /// .exe ya da makrolu belge için Windows SmartScreen ve Office uyarır.
  /// FAT/exFAT gibi işaret tutmayan disklerde sessizce geçilir.
  static Future<void> markFromInternet(String path) async {
    try {
      await File('$path:Zone.Identifier')
          .writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n');
    } on FileSystemException {
      // İşaret konamadı: dosya yine yerinde.
    }
  }

  /// %USERPROFILE%\Downloads\Köprü
  static Directory get inbox =>
      Directory('${Platform.environment['USERPROFILE']}\\Downloads\\Köprü');

  /// Çoklu seçimli "Aç" penceresi; vazgeçilirse boş liste.
  static List<String> pick() {
    const max = 32 * 1024;
    final buffer = calloc<Uint16>(max);
    final title = 'Telefona gönderilecek dosyalar'.toNativeUtf16();
    final ofn = calloc<OPENFILENAME>();
    try {
      ofn.ref
        ..lStructSize = sizeOf<OPENFILENAME>()
        ..lpstrFile = PWSTR(buffer.cast())
        ..nMaxFile = max
        ..lpstrTitle = PWSTR(title)
        ..Flags = OFN_ALLOWMULTISELECT | OFN_EXPLORER | OFN_FILEMUSTEXIST;
      if (!GetOpenFileName(ofn)) return const [];
      // Sonuç: klasör\0ad1\0ad2\0\0 ya da tek dosyada tam yol\0\0.
      final parts = <String>[];
      var start = 0;
      for (var i = 0; i < max; i++) {
        if (buffer[i] != 0) continue;
        if (i == start) break;
        parts.add(String.fromCharCodes(buffer.asTypedList(max), start, i));
        start = i + 1;
      }
      if (parts.length <= 1) return parts;
      return [for (final n in parts.skip(1)) '${parts.first}\\$n'];
    } finally {
      calloc
        ..free(buffer)
        ..free(title)
        ..free(ofn);
    }
  }

  /// Dosyayı varsayılan uygulamasıyla açar.
  static Future<void> open(String path) => Process.run('explorer', [path]);

  /// Klasörü dosya seçili olarak gösterir.
  static Future<void> reveal(String path) =>
      Process.run('explorer', ['/select,', path]);
}
