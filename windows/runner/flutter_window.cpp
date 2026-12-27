#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr const char kDesktopChannelName[] = "org.dictbund/desktop_hotkeys";

int ReadIntArg(const flutter::EncodableMap& map, const char* key, int fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* v = std::get_if<int32_t>(&it->second)) return *v;
  if (const auto* v = std::get_if<int64_t>(&it->second)) {
    return static_cast<int>(*v);
  }
  return fallback;
}

bool ReadBoolArg(const flutter::EncodableMap& map,
                 const char* key,
                 bool fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* v = std::get_if<bool>(&it->second)) return *v;
  return fallback;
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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  SetupDesktopChannel();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetupDesktopChannel() {
  hotkey_manager_ = std::make_unique<HotkeyManager>(
      GetHandle(), GetChildContent(),
      [this](bool in_foreground) { NotifySummon(in_foreground); },
      [this](const std::string& text) { NotifyLookup(text); });

  desktop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kDesktopChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  desktop_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "configure") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (!args || !hotkey_manager_) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const int mods = ReadIntArg(*args, "summonModifiers", 0);
          const int vk = ReadIntArg(*args, "summonKey", 0);
          const bool dbl_c = ReadBoolArg(*args, "doubleCtrlC", false);
          const bool alt_dbl = ReadBoolArg(*args, "altDoubleClick", false);
          const bool ok = hotkey_manager_->Configure(
              static_cast<uint32_t>(mods), static_cast<uint32_t>(vk), dbl_c,
              alt_dbl);
          result->Success(flutter::EncodableValue(ok));
          return;
        }
        if (call.method_name() == "minimize") {
          if (HWND hwnd = GetHandle()) {
            ShowWindow(hwnd, SW_MINIMIZE);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() == "focusView") {
          FocusChildContent();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });
}

void FlutterWindow::NotifySummon(bool in_foreground) {
  if (!desktop_channel_) return;
  desktop_channel_->InvokeMethod(
      "summon", std::make_unique<flutter::EncodableValue>(in_foreground));
}

void FlutterWindow::NotifyLookup(const std::string& text) {
  if (!desktop_channel_) return;
  desktop_channel_->InvokeMethod(
      "lookup", std::make_unique<flutter::EncodableValue>(text));
}

void FlutterWindow::OnDestroy() {
  hotkey_manager_.reset();
  desktop_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_COPYDATA) {
    const auto* cds = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (cds && cds->dwData == kCopyDataLookup && cds->lpData &&
        cds->cbData > 0) {
      std::string text(static_cast<const char*>(cds->lpData), cds->cbData);
      BringWindowToForeground(hwnd, GetChildContent());
      NotifyLookup(text);
      return TRUE;
    }
    if (cds && cds->dwData == kCopyDataSummon) {
      BringWindowToForeground(hwnd, GetChildContent());
      NotifySummon(false);
      return TRUE;
    }
  }

  if (hotkey_manager_ &&
      hotkey_manager_->HandleMessage(message, wparam, lparam)) {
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
