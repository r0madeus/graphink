#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <optional>
#include <variant>

#include "flutter/generated_plugin_registrant.h"

namespace {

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
          "com.r0madeus.graphink/window_chrome",
          &flutter::StandardMethodCodec::GetInstance());
  chrome_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setChrome") {
          if (const auto* map =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            ApplyChrome(GetHandle(), *map);
          }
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
