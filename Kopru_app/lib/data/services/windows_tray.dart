import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// Windows bildirim alanı: pencere kapatılınca Köprü tepside çalışmaya
/// devam eder; simgeye tıklamak pencereyi açar, sağ tık menüsünde
/// Göster ve Çıkış var.
class WindowsTray with TrayListener, WindowListener {
  WindowsTray._();

  static final instance = WindowsTray._();

  /// Pencere ilk kez tepsiye gizlendiğinde (bilgilendirme için).
  void Function()? onFirstHide;
  var _hidden = false;
  var _ready = false;

  Future<void> init() async {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);
    await trayManager.setIcon('assets/tray.ico');
    await trayManager.setToolTip('Köprü');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show', label: 'Köprü\'yü göster'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Çıkış'),
        ],
      ),
    );
    trayManager.addListener(this);
    _ready = true;
  }

  /// Simgenin üzerine gelince görünen durum metni.
  /// [init] çağrılmadıysa (testler, komut satırı) bir şey yapmaz.
  Future<void> status(String text) async {
    if (_ready) await trayManager.setToolTip(text);
  }

  Future<void> _show() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> _quit() async {
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  @override
  void onWindowClose() {
    windowManager.hide();
    if (!_hidden) {
      _hidden = true;
      onFirstHide?.call();
    }
  }

  @override
  void onTrayIconMouseDown() => _show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        _show();
      case 'quit':
        _quit();
    }
  }
}
