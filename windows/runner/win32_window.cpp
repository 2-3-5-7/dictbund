#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>

#include <algorithm>
#include <cstdint>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

constexpr const wchar_t kWindowBoundsRegKey[] =
  L"Software\\org.dictbund\\DictBund\\Window";

constexpr int kMinWindowWidth = 360;
constexpr int kMinWindowHeight = 320;

struct SavedWindowBounds {
  int left = 0;
  int top = 0;
  int width = 0;
  int height = 0;
  bool maximized = false;
};

bool ReadRegInt(HKEY key, const wchar_t* name, int* out) {
  DWORD value = 0;
  DWORD size = sizeof(value);
  if (RegGetValueW(key, nullptr, name, RRF_RT_REG_DWORD, nullptr, &value,
                   &size) != ERROR_SUCCESS) {
    return false;
  }
  *out = static_cast<int>(static_cast<int32_t>(value));
  return true;
}

bool LoadWindowBounds(SavedWindowBounds* out) {
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kWindowBoundsRegKey, 0, KEY_READ,
                    &key) != ERROR_SUCCESS) {
    return false;
  }
  int left = 0, top = 0, width = 0, height = 0, maximized = 0;
  bool ok = ReadRegInt(key, L"Left", &left) &&
            ReadRegInt(key, L"Top", &top) &&
            ReadRegInt(key, L"Width", &width) &&
            ReadRegInt(key, L"Height", &height);
  ReadRegInt(key, L"Maximized", &maximized);
  RegCloseKey(key);
  if (!ok || width < kMinWindowWidth || height < kMinWindowHeight) {
    return false;
  }
  out->left = left;
  out->top = top;
  out->width = width;
  out->height = height;
  out->maximized = maximized != 0;
  return true;
}

void WriteRegInt(HKEY key, const wchar_t* name, int value) {
  DWORD data = static_cast<DWORD>(static_cast<int32_t>(value));
  RegSetValueExW(key, name, 0, REG_DWORD,
                 reinterpret_cast<const BYTE*>(&data), sizeof(data));
}

void ClampBoundsToMonitor(SavedWindowBounds* bounds) {
  RECT rect = {bounds->left, bounds->top, bounds->left + bounds->width,
               bounds->top + bounds->height};
  HMONITOR monitor = MonitorFromRect(&rect, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(monitor, &info)) {
    return;
  }
  const RECT& work = info.rcWork;
  const int work_width = work.right - work.left;
  const int work_height = work.bottom - work.top;
  if (work_width <= 0 || work_height <= 0) {
    return;
  }
  bounds->width =
      std::clamp(bounds->width, (std::min)(kMinWindowWidth, work_width),
                 work_width);
  bounds->height =
      std::clamp(bounds->height, (std::min)(kMinWindowHeight, work_height),
                 work_height);
  bounds->left =
      std::clamp(bounds->left, static_cast<int>(work.left),
                 static_cast<int>(work.right) - bounds->width);
  bounds->top =
      std::clamp(bounds->top, static_cast<int>(work.top),
                 static_cast<int>(work.bottom) - bounds->height);
}

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  int x = 0;
  int y = 0;
  int width = 0;
  int height = 0;
  start_maximized_ = false;
  has_shown_ = false;
  has_normal_rect_ = false;

  SavedWindowBounds saved;
  if (LoadWindowBounds(&saved)) {
    ClampBoundsToMonitor(&saved);
    x = saved.left;
    y = saved.top;
    width = saved.width;
    height = saved.height;
    start_maximized_ = saved.maximized;
    last_normal_rect_ = {x, y, x + width, y + height};
    has_normal_rect_ = true;
  } else {
    const POINT target_point = {static_cast<LONG>(origin.x),
                                static_cast<LONG>(origin.y)};
    HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
    UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    double scale_factor = dpi / 96.0;
    x = Scale(origin.x, scale_factor);
    y = Scale(origin.y, scale_factor);
    width = Scale(size.width, scale_factor);
    height = Scale(size.height, scale_factor);
  }

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      x, y, width, height,
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  BOOL result = ShowWindow(window_handle_,
                           start_maximized_ ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL);
  has_shown_ = true;
  if (!start_maximized_ && window_handle_ != nullptr) {
    RECT rect{};
    if (GetWindowRect(window_handle_, &rect)) {
      last_normal_rect_ = rect;
      has_normal_rect_ = true;
    }
  }
  return result;
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_CLOSE:
      SaveWindowBounds();
      break;

    case WM_DESTROY:
      SaveWindowBounds();
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_EXITSIZEMOVE:
      if (has_shown_ && !IsZoomed(hwnd) && !IsIconic(hwnd)) {
        RECT rect{};
        if (GetWindowRect(hwnd, &rect)) {
          last_normal_rect_ = rect;
          has_normal_rect_ = true;
        }
        SaveWindowBounds();
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      if (has_shown_ &&
          (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
        if (wparam == SIZE_RESTORED) {
          RECT win_rect{};
          if (GetWindowRect(hwnd, &win_rect)) {
            last_normal_rect_ = win_rect;
            has_normal_rect_ = true;
          }
        }
        SaveWindowBounds();
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (LOWORD(wparam) != WA_INACTIVE && child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

void Win32Window::FocusChildContent() {
  if (child_content_ == nullptr || !IsWindow(child_content_)) {
    return;
  }
  DWORD my_tid = GetCurrentThreadId();
  DWORD focus_tid = 0;
  GUITHREADINFO gui{};
  gui.cbSize = sizeof(gui);
  if (GetGUIThreadInfo(0, &gui) && gui.hwndFocus != nullptr) {
    focus_tid = GetWindowThreadProcessId(gui.hwndFocus, nullptr);
  }
  bool attached = false;
  if (focus_tid != 0 && focus_tid != my_tid) {
    attached = AttachThreadInput(focus_tid, my_tid, TRUE) != FALSE;
  }
  SetFocus(child_content_);
  if (attached) {
    AttachThreadInput(focus_tid, my_tid, FALSE);
  }
}

HWND Win32Window::GetChildContent() {
  return child_content_;
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::SaveWindowBounds() noexcept {
  if (!has_shown_ || window_handle_ == nullptr) {
    return;
  }
  const bool maximized = IsZoomed(window_handle_) != FALSE;
  RECT rect{};
  if (!maximized && !IsIconic(window_handle_)) {
    if (!GetWindowRect(window_handle_, &rect)) {
      return;
    }
    last_normal_rect_ = rect;
    has_normal_rect_ = true;
  } else if (has_normal_rect_) {
    rect = last_normal_rect_;
  } else {
    WINDOWPLACEMENT wp{};
    wp.length = sizeof(wp);
    if (!GetWindowPlacement(window_handle_, &wp)) {
      return;
    }
    rect = wp.rcNormalPosition;
  }
  const int width = rect.right - rect.left;
  const int height = rect.bottom - rect.top;
  if (width < kMinWindowWidth || height < kMinWindowHeight) {
    return;
  }
  HKEY key = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kWindowBoundsRegKey, 0, nullptr, 0,
                      KEY_WRITE, nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  WriteRegInt(key, L"Left", rect.left);
  WriteRegInt(key, L"Top", rect.top);
  WriteRegInt(key, L"Width", width);
  WriteRegInt(key, L"Height", height);
  WriteRegInt(key, L"Maximized", maximized ? 1 : 0);
  RegCloseKey(key);
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}
