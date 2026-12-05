// Ekran yansıtma: birincil ekranın küçültülmüş JPEG görüntüsü. Dart FFI ile
// (DynamicLibrary.executable) ayrı bir isolate'tan çağrılır; arayüzü
// bekletmez.
#include <windows.h>
#include <objidl.h>

#include <algorithm>
#include <cstdint>
#include <mutex>

// gdiplus.h min/max ister; runner NOMINMAX tanımlıyor.
namespace Gdiplus {
using std::max;
using std::min;
}  // namespace Gdiplus
#include <gdiplus.h>

#pragma comment(lib, "gdiplus.lib")

namespace {

std::once_flag g_once;
ULONG_PTR g_token = 0;
CLSID g_jpeg{};
bool g_ready = false;

void Init() {
  Gdiplus::GdiplusStartupInput input;
  if (Gdiplus::GdiplusStartup(&g_token, &input, nullptr) != Gdiplus::Ok) {
    return;
  }
  UINT count = 0, size = 0;
  Gdiplus::GetImageEncodersSize(&count, &size);
  if (size == 0) return;
  auto* codecs = static_cast<Gdiplus::ImageCodecInfo*>(malloc(size));
  Gdiplus::GetImageEncoders(count, size, codecs);
  for (UINT i = 0; i < count; i++) {
    if (wcscmp(codecs[i].MimeType, L"image/jpeg") == 0) {
      g_jpeg = codecs[i].Clsid;
      g_ready = true;
    }
  }
  free(codecs);
}

void DrawCursor(HDC dc, int sw, int sh, int tw, int th) {
  CURSORINFO ci{sizeof(ci)};
  if (!GetCursorInfo(&ci) || !(ci.flags & CURSOR_SHOWING)) return;
  ICONINFO ii{};
  if (!GetIconInfo(ci.hCursor, &ii)) return;
  const int cw = std::max(8, MulDiv(GetSystemMetrics(SM_CXCURSOR), tw, sw));
  const int ch = std::max(8, MulDiv(GetSystemMetrics(SM_CYCURSOR), th, sh));
  const int x = MulDiv(ci.ptScreenPos.x - static_cast<int>(ii.xHotspot), tw, sw);
  const int y = MulDiv(ci.ptScreenPos.y - static_cast<int>(ii.yHotspot), th, sh);
  DrawIconEx(dc, x, y, ci.hCursor, cw, ch, 0, nullptr, DI_NORMAL);
  if (ii.hbmColor) DeleteObject(ii.hbmColor);
  if (ii.hbmMask) DeleteObject(ii.hbmMask);
}

}  // namespace

// Görüntü [last_hash] ile aynıysa JPEG üretilmez (*out = null). Dönen 0
// başarı; *out KopruScreenFree ile bırakılır. Ekran boyutu fiziksel piksel.
extern "C" __declspec(dllexport) int32_t KopruScreenCapture(
    int32_t max_width, int32_t quality, uint32_t last_hash, uint8_t** out,
    int32_t* out_len, int32_t* screen_w, int32_t* screen_h, uint32_t* hash) {
  std::call_once(g_once, Init);
  *out = nullptr;
  *out_len = 0;
  if (!g_ready) return -1;

  const int sw = GetSystemMetrics(SM_CXSCREEN);
  const int sh = GetSystemMetrics(SM_CYSCREEN);
  if (sw <= 0 || sh <= 0) return -1;
  const int tw = std::min(sw, std::max(160, static_cast<int>(max_width)));
  const int th = MulDiv(sh, tw, sw);
  *screen_w = sw;
  *screen_h = sh;

  HDC screen = GetDC(nullptr);
  HDC mem = CreateCompatibleDC(screen);
  BITMAPINFO bi{};
  bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bi.bmiHeader.biWidth = tw;
  bi.bmiHeader.biHeight = -th;  // yukarıdan aşağı
  bi.bmiHeader.biPlanes = 1;
  bi.bmiHeader.biBitCount = 32;
  bi.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HBITMAP bmp = CreateDIBSection(screen, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
  if (!bmp) {
    DeleteDC(mem);
    ReleaseDC(nullptr, screen);
    return -1;
  }
  HGDIOBJ old = SelectObject(mem, bmp);
  SetStretchBltMode(mem, HALFTONE);
  SetBrushOrgEx(mem, 0, 0, nullptr);
  StretchBlt(mem, 0, 0, tw, th, screen, 0, 0, sw, sh, SRCCOPY);
  DrawCursor(mem, sw, sh, tw, th);
  GdiFlush();

  // Değişiklik denetimi: her 7. pikselin FNV-1a özeti.
  uint32_t h = 2166136261u;
  const auto* px = static_cast<const uint32_t*>(bits);
  const size_t n = static_cast<size_t>(tw) * th;
  for (size_t i = 0; i < n; i += 7) {
    h ^= px[i];
    h *= 16777619u;
  }
  h ^= static_cast<uint32_t>(tw);
  *hash = h;

  int32_t rc = 0;
  if (h != last_hash) {
    Gdiplus::Bitmap image(tw, th, tw * 4, PixelFormat32bppRGB,
                          static_cast<BYTE*>(bits));
    IStream* stream = nullptr;
    if (SUCCEEDED(CreateStreamOnHGlobal(nullptr, TRUE, &stream))) {
      Gdiplus::EncoderParameters params{};
      ULONG q = static_cast<ULONG>(std::clamp<int32_t>(quality, 10, 95));
      params.Count = 1;
      params.Parameter[0].Guid = Gdiplus::EncoderQuality;
      params.Parameter[0].Type = Gdiplus::EncoderParameterValueTypeLong;
      params.Parameter[0].NumberOfValues = 1;
      params.Parameter[0].Value = &q;
      if (image.Save(stream, &g_jpeg, &params) == Gdiplus::Ok) {
        STATSTG st{};
        stream->Stat(&st, STATFLAG_NONAME);
        const ULONG size = st.cbSize.LowPart;
        auto* buf = static_cast<uint8_t*>(CoTaskMemAlloc(size));
        LARGE_INTEGER zero{};
        stream->Seek(zero, STREAM_SEEK_SET, nullptr);
        ULONG read = 0;
        if (buf && SUCCEEDED(stream->Read(buf, size, &read))) {
          *out = buf;
          *out_len = static_cast<int32_t>(read);
        } else {
          CoTaskMemFree(buf);
          rc = -2;
        }
      } else {
        rc = -2;
      }
      stream->Release();
    } else {
      rc = -2;
    }
  }

  SelectObject(mem, old);
  DeleteObject(bmp);
  DeleteDC(mem);
  ReleaseDC(nullptr, screen);
  return rc;
}

extern "C" __declspec(dllexport) void KopruScreenFree(uint8_t* p) {
  CoTaskMemFree(p);
}
