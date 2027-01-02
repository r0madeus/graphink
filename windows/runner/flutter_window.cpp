#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

#include <cstdint>
#include <optional>
#include <string>
#include <variant>

#include "flutter/generated_plugin_registrant.h"

namespace {

// Win32 hit-test helpers for the custom frameless title bar.
#ifndef HTMAXBUTTON
#define HTMAXBUTTON 9
#endif

int HitTestResizeEdge(HWND hwnd, LPARAM lparam) {
  if (::IsZoomed(hwnd)) return HTCLIENT;
  POINT cursor = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  RECT rect;
  ::GetWindowRect(hwnd, &rect);
  constexpr int kBorder = 6;
  const bool left = cursor.x < rect.left + kBorder;
  const bool right = cursor.x >= rect.right - kBorder;
  const bool top = cursor.y < rect.top + kBorder;
  const bool bottom = cursor.y >= rect.bottom - kBorder;
  if (!left && !right && !top && !bottom) return HTCLIENT;
  if (left && top) return HTTOPLEFT;
  if (right && top) return HTTOPRIGHT;
  if (left && bottom) return HTBOTTOMLEFT;
  if (right && bottom) return HTBOTTOMRIGHT;
  if (left) return HTLEFT;
  if (right) return HTRIGHT;
  if (top) return HTTOP;
  return HTBOTTOM;
}

// Returns true when the cursor hovers the custom Flutter maximize button
// (44x40 logical px, second from the top-right corner) so Windows 11 shows
// the native Snap Layouts flyout.
bool HitTestMaximizeButton(HWND hwnd, LPARAM lparam) {
  POINT client_pt = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  if (!::ScreenToClient(hwnd, &client_pt)) return false;
  RECT client_rect;
  if (!::GetClientRect(hwnd, &client_rect)) return false;
  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  const double scale = dpi > 0 ? (dpi / 96.0) : 1.0;
  const int button_w = static_cast<int>(44.0 * scale + 0.5);
  const int title_h = static_cast<int>(40.0 * scale + 0.5);
  const int max_right = client_rect.right - button_w;
  const int max_left = max_right - button_w;
  return client_pt.y >= client_rect.top &&
         client_pt.y < client_rect.top + title_h &&
         client_pt.x >= max_left && client_pt.x < max_right;
}

int ResizeHitTestForName(const std::string& edge) {
  if (edge == "left") return HTLEFT;
  if (edge == "right") return HTRIGHT;
  if (edge == "top") return HTTOP;
  if (edge == "bottom") return HTBOTTOM;
  if (edge == "topLeft") return HTTOPLEFT;
  if (edge == "topRight") return HTTOPRIGHT;
  if (edge == "bottomLeft") return HTBOTTOMLEFT;
  if (edge == "bottomRight") return HTBOTTOMRIGHT;
  return HTTOPLEFT;
}

// DWM attributes (defined here so older SDKs still compile).
constexpr DWORD kDwmwaUseImmersiveDarkModeOld = 19;  // Win10 1809-1903
constexpr DWORD kDwmwaUseImmersiveDarkMode = 20;     // Win10 2004+, Win11
constexpr DWORD kDwmwaBorderColor = 34;              // Win11
constexpr DWORD kDwmwaCaptionColor = 35;             // Win11
constexpr DWORD kDwmwaTextColor = 36;                // Win11

COLORREF ToColorRef(int64_t rgb) {
  return RGB((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF);
}

bool ReadInt(const flutter::EncodableMap& map, const char* key, int64_t* out) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return false;
  if (const auto* v = std::get_if<int32_t>(&it->second)) {
    *out = *v;
    return true;
  }
  if (const auto* v = std::get_if<int64_t>(&it->second)) {
    *out = *v;
    return true;
  }
  return false;
}

void ApplyChrome(HWND hwnd, const flutter::EncodableMap& map) {
  BOOL dark = TRUE;
  auto it = map.find(flutter::EncodableValue("dark"));
  if (it != map.end()) {
    if (const auto* v = std::get_if<bool>(&it->second)) dark = *v ? TRUE : FALSE;
  }
  ::DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkMode, &dark,
                          sizeof(dark));
  ::DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkModeOld, &dark,
                          sizeof(dark));
  int64_t surface = 0, ink = 0, border = 0;
  if (ReadInt(map, "surface", &surface)) {
    COLORREF c = ToColorRef(surface);
    ::DwmSetWindowAttribute(hwnd, kDwmwaCaptionColor, &c, sizeof(c));
  }
  if (ReadInt(map, "ink", &ink)) {
    COLORREF c = ToColorRef(ink);
    ::DwmSetWindowAttribute(hwnd, kDwmwaTextColor, &c, sizeof(c));
  }
  if (ReadInt(map, "border", &border)) {
    COLORREF c = ToColorRef(border);
    ::DwmSetWindowAttribute(hwnd, kDwmwaBorderColor, &c, sizeof(c));
  }
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  // Enable Windows 10/11 immersive dark title bar to match Monochrome + REC.
  BOOL use_dark_mode = TRUE;
  ::DwmSetWindowAttribute(GetHandle(), kDwmwaUseImmersiveDarkMode,
                          &use_dark_mode, sizeof(use_dark_mode));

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

  chrome_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.r0madeus.locus/window_chrome",
          &flutter::StandardMethodCodec::GetInstance());
  chrome_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HWND hwnd = GetHandle();
        const std::string& method = call.method_name();
        if (method == "setChrome") {
          if (const auto* map =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            ApplyChrome(hwnd, *map);
          }
          result->Success();
        } else if (method == "startDrag") {
          ::ReleaseCapture();
          ::SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
        } else if (method == "startResize") {
          std::string edge;
          if (const auto* map =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = map->find(flutter::EncodableValue("edge"));
            if (it != map->end()) {
              if (const auto* value = std::get_if<std::string>(&it->second)) {
                edge = *value;
              }
            }
          }
          ::ReleaseCapture();
          ::SendMessage(hwnd, WM_NCLBUTTONDOWN, ResizeHitTestForName(edge), 0);
          result->Success();
        } else if (method == "minimize") {
          ::ShowWindow(hwnd, SW_MINIMIZE);
          result->Success();
        } else if (method == "toggleMaximize") {
          if (::IsZoomed(hwnd)) {
            ::ShowWindow(hwnd, SW_RESTORE);
          } else {
            ::ShowWindow(hwnd, SW_MAXIMIZE);
          }
          result->Success();
        } else if (method == "isMaximized") {
          result->Success(flutter::EncodableValue(::IsZoomed(hwnd) != 0));
        } else if (method == "close") {
          ::PostMessage(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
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
  chrome_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Frameless custom title bar: drop the native caption while keeping the
  // Windows 10/11 shadow and edge resize behaviour.
  if (message == WM_NCCALCSIZE) {
    if (wparam == TRUE) {
      if (::IsZoomed(hwnd)) {
        auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        const int frame_x = ::GetSystemMetrics(SM_CXSIZEFRAME) +
                            ::GetSystemMetrics(SM_CXPADDEDBORDER);
        const int frame_y = ::GetSystemMetrics(SM_CYSIZEFRAME) +
                            ::GetSystemMetrics(SM_CXPADDEDBORDER);
        params->rgrc[0].left += frame_x;
        params->rgrc[0].right -= frame_x;
        params->rgrc[0].top += frame_y;
        params->rgrc[0].bottom -= frame_y;
      }
      return 0;
    }
  }
  if (message == WM_NCHITTEST) {
    const int hit = HitTestResizeEdge(hwnd, lparam);
    if (hit != HTCLIENT) return hit;
    if (HitTestMaximizeButton(hwnd, lparam)) return HTMAXBUTTON;
  }
  if (message == WM_NCLBUTTONDOWN && wparam == HTMAXBUTTON) {
    return 0;
  }
  if (message == WM_NCLBUTTONUP && wparam == HTMAXBUTTON) {
    ::ShowWindow(hwnd, ::IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
