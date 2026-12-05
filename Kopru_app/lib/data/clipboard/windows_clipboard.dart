import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'system_clipboard.dart';

/// Windows panosu (CF_UNICODETEXT).
class WindowsClipboard implements SystemClipboard {
  @override
  int get sequence => GetClipboardSequenceNumber();

  /// Pano başka bir uygulamada açıksa kısa aralıklarla yeniden dener.
  Future<bool> _open() async {
    for (var i = 0; i < 6; i++) {
      if (OpenClipboard(null).value) return true;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    return false;
  }

  /// Şifre yöneticilerinin "gizli" işaretleri. Biri varsa içerik telefona
  /// gönderilmez.
  static final _secretFlags = [
    for (final n in const [
      'ExcludeClipboardContentFromMonitorProcessing',
      'Clipboard Viewer Ignore',
    ])
      _format(n),
  ];

  /// Değeri 0 (DWORD) ise içerik geçmişe ya da buluta girmemeli.
  static final _optOut = [
    _format('CanIncludeInClipboardHistory'),
    _format('CanUploadToCloudClipboard'),
  ];

  static int _format(String name) {
    final n = name.toNativeUtf16();
    try {
      return RegisterClipboardFormat(PCWSTR(n)).value;
    } finally {
      calloc.free(n);
    }
  }

  /// Pano açıkken çağrılır.
  static bool _isSecret() {
    for (final f in _secretFlags) {
      if (f != 0 && IsClipboardFormatAvailable(f).value) return true;
    }
    for (final f in _optOut) {
      if (f == 0 || !IsClipboardFormatAvailable(f).value) continue;
      final handle = GetClipboardData(f).value;
      if (!handle.isValid) continue;
      final mem = HGLOBAL(handle);
      final ptr = GlobalLock(mem).value;
      if (ptr.address == 0) continue;
      try {
        if (ptr.cast<Uint32>().value == 0) return true;
      } finally {
        GlobalUnlock(mem);
      }
    }
    return false;
  }

  @override
  Future<String?> read() async {
    if (!IsClipboardFormatAvailable(CF_UNICODETEXT).value) return null;
    if (!await _open()) return null;
    try {
      if (_isSecret()) return null;
      final handle = GetClipboardData(CF_UNICODETEXT).value;
      if (!handle.isValid) return null;
      final mem = HGLOBAL(handle);
      final ptr = GlobalLock(mem).value;
      if (ptr.address == 0) return null;
      try {
        return ptr.cast<Utf16>().toDartString();
      } finally {
        GlobalUnlock(mem);
      }
    } finally {
      CloseClipboard();
    }
  }

  @override
  Future<void> write(String text) async {
    if (!await _open()) return;
    try {
      EmptyClipboard();
      // UTF-16 ve sondaki boş karakter.
      final units = text.codeUnits;
      final mem = GlobalAlloc(GMEM_MOVEABLE, (units.length + 1) * 2).value;
      if (!mem.isValid) return;
      final ptr = GlobalLock(mem).value.cast<Uint16>();
      ptr.asTypedList(units.length + 1)
        ..setAll(0, units)
        ..[units.length] = 0;
      GlobalUnlock(mem);
      // Başarılıysa belleğin sahibi artık sistem.
      if (!SetClipboardData(CF_UNICODETEXT, HANDLE(mem)).value.isValid) {
        GlobalFree(mem);
      }
    } finally {
      CloseClipboard();
    }
  }
}
