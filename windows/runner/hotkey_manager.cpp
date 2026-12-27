#include "hotkey_manager.h"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace {

constexpr int kSummonHotkeyId = 1;
constexpr UINT_PTR kCaptureTimerId = 0x4442;
constexpr UINT kMsgDoubleCtrlC = WM_APP + 101;
constexpr UINT kMsgAltDoubleClick = WM_APP + 102;

constexpr ULONGLONG kDoubleCtrlCWindowMs = 450;
constexpr UINT kAltCopyDelayMs = 45;
constexpr UINT kPollIntervalMs = 15;
constexpr int kMaxDoubleCtrlCTicks = 10;   // ~150ms
constexpr int kMaxAltDblClickTicks = 20;   // ~300ms
constexpr SIZE_T kMaxBackupBlobBytes = 32 * 1024 * 1024;  // 32 MB safety cap

std::string WideToUtf8(const wchar_t* wide, int wide_len = -1) {
  if (!wide) return {};
  int needed = WideCharToMultiByte(CP_UTF8, 0, wide, wide_len, nullptr, 0,
                                   nullptr, nullptr);
  if (needed <= 0) return {};
  std::string out(static_cast<size_t>(needed), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide, wide_len, out.data(), needed, nullptr,
                      nullptr);
  // Strip trailing NUL when wide_len == -1.
  while (!out.empty() && out.back() == '\0') {
    out.pop_back();
  }
  return out;
}

std::string TrimUtf8(const std::string& input) {
  size_t start = 0;
  while (start < input.size() &&
         (input[start] == ' ' || input[start] == '\t' ||
          input[start] == '\r' || input[start] == '\n')) {
    start++;
  }
  size_t end = input.size();
  while (end > start &&
         (input[end - 1] == ' ' || input[end - 1] == '\t' ||
          input[end - 1] == '\r' || input[end - 1] == '\n')) {
    end--;
  }
  return input.substr(start, end - start);
}

bool OpenClipboardWithRetry(HWND hwnd) {
  for (int i = 0; i < 6; ++i) {
    if (OpenClipboard(hwnd)) return true;
    Sleep(8);
  }
  return false;
}

bool IsCopyableClipboardFormat(UINT fmt, bool has_unicode_text) {
  // Skip GDI handle / owner-display / private formats that are not HGLOBAL
  // memory buffers, and skip legacy ANSI text when Unicode is already backed up
  // (Windows auto-synthesizes CF_TEXT/CF_OEMTEXT from CF_UNICODETEXT).
  switch (fmt) {
    case CF_BITMAP:
    case CF_METAFILEPICT:
    case CF_ENHMETAFILE:
    case CF_PALETTE:
    case CF_OWNERDISPLAY:
    case CF_DSPTEXT:
    case CF_DSPBITMAP:
    case CF_DSPMETAFILEPICT:
    case CF_DSPENHMETAFILE:
      return false;
    case CF_TEXT:
    case CF_OEMTEXT:
    case CF_LOCALE:
      return !has_unicode_text;
    default:
      break;
  }
  if ((fmt >= CF_PRIVATEFIRST && fmt <= CF_PRIVATELAST) ||
      (fmt >= CF_GDIOBJFIRST && fmt <= CF_GDIOBJLAST)) {
    return false;
  }
  return true;
}

void SendAltMaskAndCtrlC() {
  std::vector<INPUT> inputs;
  auto push_key = [&](WORD vk, DWORD flags = 0) {
    INPUT in{};
    in.type = INPUT_KEYBOARD;
    in.ki.wVk = vk;
    in.ki.dwFlags = flags;
    inputs.push_back(in);
  };

  // Mask Alt release with an unassigned virtual key (same mechanism as AHK
  // #MenuMaskKey) so releasing Alt does not activate the target window's menu.
  const bool lalt = (GetAsyncKeyState(VK_LMENU) & 0x8000) != 0;
  const bool ralt = (GetAsyncKeyState(VK_RMENU) & 0x8000) != 0;
  if (lalt || ralt) {
    push_key(0xE8, 0);
    push_key(0xE8, KEYEVENTF_KEYUP);
    if (lalt) push_key(VK_LMENU, KEYEVENTF_KEYUP);
    if (ralt) push_key(VK_RMENU, KEYEVENTF_KEYUP);
  }

  push_key(VK_CONTROL, 0);
  push_key('C', 0);
  push_key('C', KEYEVENTF_KEYUP);
  push_key(VK_CONTROL, KEYEVENTF_KEYUP);

  SendInput(static_cast<UINT>(inputs.size()), inputs.data(), sizeof(INPUT));
}

}  // namespace

void BringWindowToForeground(HWND hwnd, HWND child_focus) {
  if (!hwnd || !IsWindow(hwnd)) return;
  if (IsIconic(hwnd)) {
    ShowWindow(hwnd, SW_RESTORE);
  } else if (!IsWindowVisible(hwnd)) {
    ShowWindow(hwnd, SW_SHOW);
  }

  HWND fg = GetForegroundWindow();
  DWORD my_tid = GetCurrentThreadId();
  DWORD target_tid = 0;
  if (fg && fg != hwnd) {
    target_tid = GetWindowThreadProcessId(fg, nullptr);
  } else {
    // When DictBund is already foreground, an embedded WebView2 child HWND
    // (msedgewebview2.exe) may hold focus on another thread.
    GUITHREADINFO gui{};
    gui.cbSize = sizeof(gui);
    if (GetGUIThreadInfo(0, &gui) && gui.hwndFocus != nullptr) {
      target_tid = GetWindowThreadProcessId(gui.hwndFocus, nullptr);
    }
  }
  bool attached = false;
  if (target_tid != 0 && target_tid != my_tid) {
    attached = AttachThreadInput(target_tid, my_tid, TRUE) != FALSE;
  }
  BringWindowToTop(hwnd);
  SetForegroundWindow(hwnd);
  SetActiveWindow(hwnd);
  if (child_focus && IsWindow(child_focus)) {
    SetFocus(child_focus);
  } else {
    SetFocus(hwnd);
  }
  if (attached) {
    AttachThreadInput(target_tid, my_tid, FALSE);
  }
}

HotkeyManager* HotkeyManager::instance_ = nullptr;

HotkeyManager::HotkeyManager(HWND hwnd,
                             HWND flutter_view_hwnd,
                             SummonCallback on_summon,
                             LookupCallback on_lookup)
    : hwnd_(hwnd),
      flutter_view_hwnd_(flutter_view_hwnd),
      on_summon_(std::move(on_summon)),
      on_lookup_(std::move(on_lookup)) {
  instance_ = this;
}

HotkeyManager::~HotkeyManager() {
  CancelPendingCapture();
  if (summon_registered_ && hwnd_) {
    UnregisterHotKey(hwnd_, kSummonHotkeyId);
    summon_registered_ = false;
  }
  UninstallHooks();
  if (instance_ == this) {
    instance_ = nullptr;
  }
}

bool HotkeyManager::Configure(uint32_t summon_modifiers,
                              uint32_t summon_vk,
                              bool enable_double_ctrl_c,
                              bool enable_alt_double_click) {
  enable_double_ctrl_c_ = enable_double_ctrl_c;
  enable_alt_double_click_ = enable_alt_double_click;
  UpdateHooks();

  if (summon_registered_ && hwnd_) {
    UnregisterHotKey(hwnd_, kSummonHotkeyId);
    summon_registered_ = false;
  }
  if (summon_vk == 0 || !hwnd_) {
    return true;
  }
  const UINT mods = static_cast<UINT>(summon_modifiers) | MOD_NOREPEAT;
  if (RegisterHotKey(hwnd_, kSummonHotkeyId, mods,
                     static_cast<UINT>(summon_vk))) {
    summon_registered_ = true;
    return true;
  }
  return false;
}

void HotkeyManager::UpdateHooks() {
  if (enable_double_ctrl_c_) {
    if (!keyboard_hook_) {
      keyboard_hook_ = SetWindowsHookExW(
          WH_KEYBOARD_LL, &HotkeyManager::LowLevelKeyboardProc,
          GetModuleHandleW(nullptr), 0);
    }
  } else if (keyboard_hook_) {
    UnhookWindowsHookEx(keyboard_hook_);
    keyboard_hook_ = nullptr;
    ctrl_c_held_ = false;
    last_ctrl_c_ms_ = 0;
  }

  if (enable_alt_double_click_) {
    if (!mouse_hook_) {
      mouse_hook_ = SetWindowsHookExW(
          WH_MOUSE_LL, &HotkeyManager::LowLevelMouseProc,
          GetModuleHandleW(nullptr), 0);
    }
  } else if (mouse_hook_) {
    UnhookWindowsHookEx(mouse_hook_);
    mouse_hook_ = nullptr;
    last_alt_click_ms_ = 0;
    pending_alt_dblclick_ = false;
  }
}

void HotkeyManager::UninstallHooks() {
  if (keyboard_hook_) {
    UnhookWindowsHookEx(keyboard_hook_);
    keyboard_hook_ = nullptr;
  }
  if (mouse_hook_) {
    UnhookWindowsHookEx(mouse_hook_);
    mouse_hook_ = nullptr;
  }
}

bool HotkeyManager::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  switch (message) {
    case WM_HOTKEY:
      if (wparam == kSummonHotkeyId) {
        const bool view_focused =
            flutter_view_hwnd_ != nullptr && GetFocus() == flutter_view_hwnd_;
        const bool in_foreground =
            (GetForegroundWindow() == hwnd_) && !IsIconic(hwnd_) && view_focused;
        if (!in_foreground) {
          BringWindowToForeground(hwnd_, flutter_view_hwnd_);
        }
        if (on_summon_) on_summon_(in_foreground);
        return true;
      }
      return false;

    case kMsgDoubleCtrlC:
      StartDoubleCtrlCPoll();
      return true;

    case kMsgAltDoubleClick:
      StartAltDoubleClickCapture();
      return true;

    case WM_TIMER:
      if (wparam != kCaptureTimerId) return false;
      if (pending_mode_ == PendingMode::kDoubleCtrlC) {
        FinishDoubleCtrlCPoll();
      } else if (pending_mode_ == PendingMode::kAltDblClickWaitCopy) {
        KillTimer(hwnd_, kCaptureTimerId);
        has_clipboard_backup_ = BackupClipboard();
        pre_copy_seq_ = GetClipboardSequenceNumber();
        SendAltMaskAndCtrlC();
        pending_mode_ = PendingMode::kAltDblClickPoll;
        poll_ticks_ = 0;
        SetTimer(hwnd_, kCaptureTimerId, kPollIntervalMs, nullptr);
      } else if (pending_mode_ == PendingMode::kAltDblClickPoll) {
        FinishAltDoubleClickPoll();
      } else {
        KillTimer(hwnd_, kCaptureTimerId);
      }
      return true;
  }
  return false;
}

void HotkeyManager::CancelPendingCapture() {
  if (hwnd_) {
    KillTimer(hwnd_, kCaptureTimerId);
  }
  if (has_clipboard_backup_) {
    RestoreClipboard();
  }
  pending_mode_ = PendingMode::kNone;
  poll_ticks_ = 0;
}

void HotkeyManager::StartDoubleCtrlCPoll() {
  if (!enable_double_ctrl_c_ || !hwnd_) return;
  CancelPendingCapture();
  pre_copy_seq_ = GetClipboardSequenceNumber();
  pending_mode_ = PendingMode::kDoubleCtrlC;
  poll_ticks_ = 0;
  // Give the target app a brief moment to finish writing the 2nd Ctrl+C.
  SetTimer(hwnd_, kCaptureTimerId, 45, nullptr);
}

void HotkeyManager::FinishDoubleCtrlCPoll() {
  poll_ticks_++;
  const DWORD seq = GetClipboardSequenceNumber();
  if (seq == pre_copy_seq_ && poll_ticks_ < kMaxDoubleCtrlCTicks) {
    SetTimer(hwnd_, kCaptureTimerId, kPollIntervalMs, nullptr);
    return;
  }
  KillTimer(hwnd_, kCaptureTimerId);
  pending_mode_ = PendingMode::kNone;

  std::string text;
  if (ReadClipboardUnicodeText(&text)) {
    text = TrimUtf8(text);
    if (!text.empty()) {
      BringWindowToForeground(hwnd_, flutter_view_hwnd_);
      if (on_lookup_) on_lookup_(text);
    }
  }
}

void HotkeyManager::StartAltDoubleClickCapture() {
  if (!enable_alt_double_click_ || !hwnd_) return;
  CancelPendingCapture();
  pending_mode_ = PendingMode::kAltDblClickWaitCopy;
  poll_ticks_ = 0;
  // Wait briefly for the target control to finish selecting the double-clicked word.
  SetTimer(hwnd_, kCaptureTimerId, kAltCopyDelayMs, nullptr);
}

void HotkeyManager::FinishAltDoubleClickPoll() {
  poll_ticks_++;
  const DWORD seq = GetClipboardSequenceNumber();
  const bool changed = (seq != pre_copy_seq_);
  if (!changed && poll_ticks_ < kMaxAltDblClickTicks) {
    return;
  }
  KillTimer(hwnd_, kCaptureTimerId);
  pending_mode_ = PendingMode::kNone;

  std::string captured;
  if (changed) {
    ReadClipboardUnicodeText(&captured);
    captured = TrimUtf8(captured);
  }
  if (has_clipboard_backup_) {
    RestoreClipboard();
  }
  if (!captured.empty()) {
    BringWindowToForeground(hwnd_, flutter_view_hwnd_);
    if (on_lookup_) on_lookup_(captured);
  }
}

bool HotkeyManager::BackupClipboard() {
  clipboard_backup_.clear();
  if (!OpenClipboardWithRetry(hwnd_)) return false;

  const bool has_unicode = IsClipboardFormatAvailable(CF_UNICODETEXT) != FALSE;
  const UINT fmt_history =
      RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  const UINT fmt_monitor =
      RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");

  UINT fmt = 0;
  while ((fmt = EnumClipboardFormats(fmt)) != 0) {
    if (fmt == fmt_history || fmt == fmt_monitor) continue;
    if (!IsCopyableClipboardFormat(fmt, has_unicode)) continue;

    HANDLE handle = GetClipboardData(fmt);
    if (!handle) continue;
    SIZE_T size = GlobalSize(handle);
    if (size == 0 || size > kMaxBackupBlobBytes) continue;
    void* ptr = GlobalLock(handle);
    if (!ptr) continue;

    ClipboardBlob blob;
    blob.format = fmt;
    blob.data.resize(size);
    std::memcpy(blob.data.data(), ptr, size);
    GlobalUnlock(handle);
    clipboard_backup_.push_back(std::move(blob));
  }
  CloseClipboard();
  return true;
}

void HotkeyManager::RestoreClipboard() {
  has_clipboard_backup_ = false;
  if (!OpenClipboardWithRetry(hwnd_)) {
    clipboard_backup_.clear();
    return;
  }
  EmptyClipboard();
  for (const auto& blob : clipboard_backup_) {
    HGLOBAL mem = GlobalAlloc(GMEM_MOVEABLE, blob.data.size());
    if (!mem) continue;
    void* ptr = GlobalLock(mem);
    if (!ptr) {
      GlobalFree(mem);
      continue;
    }
    std::memcpy(ptr, blob.data.data(), blob.data.size());
    GlobalUnlock(mem);
    if (!SetClipboardData(blob.format, mem)) {
      GlobalFree(mem);
    }
  }
  // Mark restored clipboard content so Windows Win+V history does not record
  // a duplicate entry for the restored data.
  auto set_zero_dword_format = [](const wchar_t* name) {
    UINT fmt = RegisterClipboardFormatW(name);
    if (!fmt) return;
    HGLOBAL mem = GlobalAlloc(GMEM_MOVEABLE, sizeof(DWORD));
    if (!mem) return;
    if (void* ptr = GlobalLock(mem)) {
      *static_cast<DWORD*>(ptr) = 0;
      GlobalUnlock(mem);
      if (!SetClipboardData(fmt, mem)) GlobalFree(mem);
    } else {
      GlobalFree(mem);
    }
  };
  set_zero_dword_format(L"CanIncludeInClipboardHistory");
  set_zero_dword_format(L"ExcludeClipboardContentFromMonitorProcessing");

  CloseClipboard();
  clipboard_backup_.clear();
}

bool HotkeyManager::ReadClipboardUnicodeText(std::string* out_utf8) {
  if (!IsClipboardFormatAvailable(CF_UNICODETEXT)) return false;
  if (!OpenClipboardWithRetry(hwnd_)) return false;
  bool ok = false;
  HANDLE handle = GetClipboardData(CF_UNICODETEXT);
  if (handle) {
    const wchar_t* wide = static_cast<const wchar_t*>(GlobalLock(handle));
    if (wide) {
      *out_utf8 = WideToUtf8(wide);
      GlobalUnlock(handle);
      ok = true;
    }
  }
  CloseClipboard();
  return ok;
}

// static
LRESULT CALLBACK HotkeyManager::LowLevelKeyboardProc(int nCode,
                                                     WPARAM wparam,
                                                     LPARAM lparam) {
  auto* self = instance_;
  if (nCode == HC_ACTION && self && self->enable_double_ctrl_c_) {
    const auto* kbd = reinterpret_cast<const KBDLLHOOKSTRUCT*>(lparam);
    if ((kbd->flags & LLKHF_INJECTED) == 0 && kbd->vkCode == 'C') {
      if (wparam == WM_KEYUP || wparam == WM_SYSKEYUP) {
        self->ctrl_c_held_ = false;
      } else if ((wparam == WM_KEYDOWN || wparam == WM_SYSKEYDOWN) &&
                 !self->ctrl_c_held_) {
        self->ctrl_c_held_ = true;
        const bool ctrl = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
        const bool alt = (GetAsyncKeyState(VK_MENU) & 0x8000) != 0;
        const bool shift = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
        const bool win = ((GetAsyncKeyState(VK_LWIN) & 0x8000) != 0) ||
                         ((GetAsyncKeyState(VK_RWIN) & 0x8000) != 0);
        if (ctrl && !alt && !shift && !win) {
          const ULONGLONG now = GetTickCount64();
          if (self->last_ctrl_c_ms_ != 0 &&
              (now - self->last_ctrl_c_ms_) <= kDoubleCtrlCWindowMs) {
            self->last_ctrl_c_ms_ = 0;
            PostMessageW(self->hwnd_, kMsgDoubleCtrlC, 0, 0);
          } else {
            self->last_ctrl_c_ms_ = now;
          }
        } else {
          self->last_ctrl_c_ms_ = 0;
        }
      }
    }
  }
  return CallNextHookEx(nullptr, nCode, wparam, lparam);
}

// static
LRESULT CALLBACK HotkeyManager::LowLevelMouseProc(int nCode,
                                                  WPARAM wparam,
                                                  LPARAM lparam) {
  auto* self = instance_;
  if (nCode == HC_ACTION && self && self->enable_alt_double_click_) {
    const auto* ms = reinterpret_cast<const MSLLHOOKSTRUCT*>(lparam);
    if ((ms->flags & LLMHF_INJECTED) == 0) {
      if (wparam == WM_LBUTTONDOWN) {
        const bool alt = (GetAsyncKeyState(VK_MENU) & 0x8000) != 0;
        const bool ctrl = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
        const bool shift = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
        if (alt && !ctrl && !shift) {
          const ULONGLONG now = GetTickCount64();
          const UINT dbl_time = GetDoubleClickTime();
          const int max_dx = GetSystemMetrics(SM_CXDOUBLECLK);
          const int max_dy = GetSystemMetrics(SM_CYDOUBLECLK);
          const int dx = std::abs(ms->pt.x - self->last_alt_click_pt_.x);
          const int dy = std::abs(ms->pt.y - self->last_alt_click_pt_.y);
          if (self->last_alt_click_ms_ != 0 &&
              (now - self->last_alt_click_ms_) <= dbl_time &&
              dx <= max_dx && dy <= max_dy) {
            self->pending_alt_dblclick_ = true;
            self->last_alt_click_ms_ = 0;
          } else {
            self->pending_alt_dblclick_ = false;
            self->last_alt_click_ms_ = now;
            self->last_alt_click_pt_ = ms->pt;
          }
        } else {
          self->pending_alt_dblclick_ = false;
          self->last_alt_click_ms_ = 0;
        }
      } else if (wparam == WM_LBUTTONUP) {
        if (self->pending_alt_dblclick_) {
          self->pending_alt_dblclick_ = false;
          PostMessageW(self->hwnd_, kMsgAltDoubleClick, 0, 0);
        }
      }
    }
  }
  return CallNextHookEx(nullptr, nCode, wparam, lparam);
}
