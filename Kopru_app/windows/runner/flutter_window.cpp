#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuShow = 1;
constexpr UINT kMenuQuit = 2;

// En küçük pencere boyutu (mantıksal piksel).
constexpr int kMinWidth = 900;
constexpr int kMinHeight = 620;

std::wstring Utf16(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                              nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                      w.data(), n);
  return w;
}

std::string StringArg(const flutter::EncodableMap& args, const char* key) {
  auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return std::string();
  const auto* s = std::get_if<std::string>(&it->second);
  return s ? *s : std::string();
}

// Sabit boyutlu WCHAR dizisine sığdırarak kopyalar.
template <size_t N>
void CopyText(WCHAR (&to)[N], const std::wstring& from) {
  wcsncpy_s(to, N, from.c_str(), _TRUNCATE);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetUpTray();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  tray_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  if (taskbar_created_ != 0 && message == taskbar_created_) {
    // Gezgin yeniden başladı: simge kayboldu, yeniden ekle.
    tray_added_ = false;
    if (tray_wanted_) AddTrayIcon();
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_CLOSE:
      if (tray_added_ && !quitting_) {
        ShowWindow(hwnd, SW_HIDE);
        if (!hidden_once_ && tray_channel_) {
          hidden_once_ = true;
          tray_channel_->InvokeMethod("hidden", nullptr);
        }
        return 0;
      }
      break;
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      double scale = GetDpiForWindow(hwnd) / 96.0;
      info->ptMinTrackSize.x = static_cast<LONG>(kMinWidth * scale);
      info->ptMinTrackSize.y = static_cast<LONG>(kMinHeight * scale);
      return 0;
    }
    case kTrayMessage:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
          ShowFromTray();
          break;
        case WM_RBUTTONUP:
        case WM_CONTEXTMENU:
          ShowTrayMenu();
          break;
      }
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::SetUpTray() {
  taskbar_created_ = RegisterWindowMessage(L"TaskbarCreated");
  tray_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "kopru/tray",
      &flutter::StandardMethodCodec::GetInstance());
  tray_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
        const std::string& method = call.method_name();
        if (method == "init") {
          tray_wanted_ = true;
          AddTrayIcon();
          result->Success(flutter::EncodableValue(tray_added_));
        } else if (method == "tip") {
          tray_tip_ = args ? Utf16(StringArg(*args, "text")) : L"Köprü";
          if (tray_added_) {
            tray_.uFlags = NIF_TIP;
            CopyText(tray_.szTip, tray_tip_);
            Shell_NotifyIcon(NIM_MODIFY, &tray_);
          }
          result->Success();
        } else if (method == "balloon") {
          bool ok = false;
          // Kilit ekranındayken telefon bildirimi gösterilmez: içerik
          // masanın başındaki herkese görünmesin.
          HDESK desk = OpenInputDesktop(0, FALSE, DESKTOP_SWITCHDESKTOP);
          const bool locked = desk == nullptr;
          if (desk) CloseDesktop(desk);
          if (tray_added_ && args && !locked) {
            tray_.uFlags = NIF_INFO;
            CopyText(tray_.szInfoTitle, Utf16(StringArg(*args, "title")));
            std::wstring body = Utf16(StringArg(*args, "body"));
            CopyText(tray_.szInfo, body.empty() ? L" " : body);
            tray_.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON;
            ok = Shell_NotifyIcon(NIM_MODIFY, &tray_) == TRUE;
          }
          result->Success(flutter::EncodableValue(ok));
        } else if (method == "show") {
          ShowFromTray();
          result->Success();
        } else if (method == "quit") {
          result->Success();
          Quit();
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::AddTrayIcon() {
  if (tray_added_) return;
  tray_ = {};
  tray_.cbSize = sizeof(NOTIFYICONDATA);
  tray_.hWnd = GetHandle();
  tray_.uID = kTrayId;
  tray_.uFlags = NIF_ICON | NIF_TIP | NIF_MESSAGE;
  tray_.uCallbackMessage = kTrayMessage;
  tray_.hIcon = static_cast<HICON>(
      LoadImage(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON),
                IMAGE_ICON, GetSystemMetrics(SM_CXSMICON),
                GetSystemMetrics(SM_CYSMICON), 0));
  tray_.hBalloonIcon = static_cast<HICON>(
      LoadImage(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON),
                IMAGE_ICON, GetSystemMetrics(SM_CXICON),
                GetSystemMetrics(SM_CYICON), 0));
  CopyText(tray_.szTip, tray_tip_);
  tray_added_ = Shell_NotifyIcon(NIM_ADD, &tray_) == TRUE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_added_) return;
  Shell_NotifyIcon(NIM_DELETE, &tray_);
  if (tray_.hIcon) DestroyIcon(tray_.hIcon);
  if (tray_.hBalloonIcon) DestroyIcon(tray_.hBalloonIcon);
  tray_added_ = false;
}

void FlutterWindow::ShowFromTray() {
  HWND hwnd = GetHandle();
  if (IsIconic(hwnd)) {
    ShowWindow(hwnd, SW_RESTORE);
  } else {
    ShowWindow(hwnd, SW_SHOW);
  }
  SetForegroundWindow(hwnd);
}

void FlutterWindow::ShowTrayMenu() {
  HWND hwnd = GetHandle();
  HMENU menu = CreatePopupMenu();
  AppendMenu(menu, MF_STRING, kMenuShow, L"Köprü'yü göster");
  AppendMenu(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenu(menu, MF_STRING, kMenuQuit, L"Çıkış");
  SetMenuDefaultItem(menu, kMenuShow, FALSE);
  POINT p;
  GetCursorPos(&p);
  // Menü dışına tıklanınca kapanması için pencere önde olmalı.
  SetForegroundWindow(hwnd);
  UINT cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
                            p.x, p.y, 0, hwnd, nullptr);
  DestroyMenu(menu);
  if (cmd == kMenuShow) ShowFromTray();
  if (cmd == kMenuQuit) Quit();
}

void FlutterWindow::Quit() {
  quitting_ = true;
  RemoveTrayIcon();
  PostMessage(GetHandle(), WM_CLOSE, 0, 0);
}
