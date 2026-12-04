import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Windows bildirimi: balon bildirimi gösterir (Windows 10/11'de normal
/// bildirim olarak görünür). [shareAppTray] ise uygulamanın tepsi simgesini
/// (tray_manager: ana pencere, kimlik 0) kullanır; değilse kendi gizli
/// penceresiyle ayrı bir simge koyar (komut satırı sunucusu).
class WindowsNotifier {
  WindowsNotifier({this.shareAppTray = false});

  final bool shareAppTray;
  HWND? _window;
  var _shared = false;
  Pointer<NOTIFYICONDATA>? _data;

  /// Flutter penceresinin simgesi (runner kaynak numarası 101).
  static const _appIcon = 101;

  bool _ensure() {
    if (_data != null) return true;
    if (shareAppTray && _attach()) return true;
    final cls = 'STATIC'.toNativeUtf16();
    final name = 'KopruNotifier'.toNativeUtf16();
    try {
      // Simgeyi tanımlayan görünmez pencere; mesaj almasına gerek yok.
      final hwnd = CreateWindowEx(
        WINDOW_EX_STYLE(0),
        PCWSTR(cls),
        PCWSTR(name),
        WINDOW_STYLE(0),
        0,
        0,
        0,
        0,
        null,
        null,
        null,
        null,
      ).value;
      if (hwnd.address == 0) return false;
      final module = GetModuleHandle(null).value;
      var icon = LoadIcon(
        HINSTANCE(module),
        PCWSTR(MAKEINTRESOURCE(_appIcon)),
      ).value;
      if (!icon.isValid) icon = LoadIcon(null, IDI_APPLICATION).value;
      final d = calloc<NOTIFYICONDATA>();
      d.ref
        ..cbSize = sizeOf<NOTIFYICONDATA>()
        ..hWnd = hwnd
        ..uID = 1
        ..uFlags = NIF_ICON | NIF_TIP
        ..hIcon = icon
        ..szTip = 'Köprü';
      if (!Shell_NotifyIcon(NIM_ADD, d)) {
        calloc.free(d);
        DestroyWindow(hwnd);
        return false;
      }
      _window = hwnd;
      _data = d;
      return true;
    } finally {
      calloc
        ..free(cls)
        ..free(name);
    }
  }

  /// Uygulamanın kendi ana penceresine bağlı tepsi simgesini bulur.
  bool _attach() {
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    final pid = calloc<Uint32>();
    try {
      final hwnd = FindWindow(PCWSTR(cls), null).value;
      if (hwnd.address == 0) return false;
      GetWindowThreadProcessId(hwnd, pid);
      if (pid.value != GetCurrentProcessId()) return false;
      final d = calloc<NOTIFYICONDATA>();
      d.ref
        ..cbSize = sizeOf<NOTIFYICONDATA>()
        ..hWnd = hwnd
        ..uID = 0;
      _data = d;
      _shared = true;
      return true;
    } finally {
      calloc
        ..free(cls)
        ..free(pid);
    }
  }

  /// Bildirim gösterir; başarısızsa false.
  bool show(String title, String body) {
    if (!_ensure()) return false;
    final d = _data!;
    d.ref
      ..uFlags = _shared ? NIF_INFO : NIF_INFO | NIF_ICON | NIF_TIP
      ..szInfoTitle = _cut(title, 63)
      ..szInfo = _cut(body.isEmpty ? ' ' : body, 255)
      ..dwInfoFlags = NIIF_NONE;
    return Shell_NotifyIcon(NIM_MODIFY, d);
  }

  void dispose() {
    final d = _data;
    if (d != null) {
      // Paylaşılan simge tray_manager'ındır; o kaldırır.
      if (!_shared) Shell_NotifyIcon(NIM_DELETE, d);
      calloc.free(d);
    }
    final w = _window;
    if (w != null) DestroyWindow(w);
    _data = null;
    _window = null;
  }

  static String _cut(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max - 1)}…';
}
