#ifndef RUNNER_HOTKEY_MANAGER_H_
#define RUNNER_HOTKEY_MANAGER_H_

#include <windows.h>

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

// Single-instance WM_COPYDATA tags.
constexpr ULONG_PTR kCopyDataSummon = 0x44425355;  // 'DBSU'
constexpr ULONG_PTR kCopyDataLookup = 0x44424C4B;  // 'DBLK'

// Brings a top-level window to the foreground, restoring it if minimized,
// and optionally focuses its child Flutter view HWND.
void BringWindowToForeground(HWND hwnd, HWND child_focus = nullptr);

// Manages PC global summon hotkey (RegisterHotKey), Double Ctrl+C lookup,
// and Alt + Left Double-Click lookup (with full clipboard backup & restore).
class HotkeyManager {
 public:
  using SummonCallback = std::function<void(bool in_foreground)>;
  using LookupCallback = std::function<void(const std::string& text)>;

  HotkeyManager(HWND hwnd,
                HWND flutter_view_hwnd,
                SummonCallback on_summon,
                LookupCallback on_lookup);
  ~HotkeyManager();

  // Applies the current desktop shortcut settings.
  // Returns true if the summon hotkey was disabled or registered cleanly,
  // false if RegisterHotKey failed (e.g. already taken by another app).
  bool Configure(uint32_t summon_modifiers,
                 uint32_t summon_vk,
                 bool enable_double_ctrl_c,
                 bool enable_alt_double_click);

  // Handles WM_HOTKEY, WM_TIMER, and internal WM_APP_* messages.
  // Returns true if the message was consumed.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  struct ClipboardBlob {
    UINT format = 0;
    std::vector<uint8_t> data;
  };

  void UpdateHooks();
  void UninstallHooks();

  void StartDoubleCtrlCPoll();
  void StartAltDoubleClickCapture();
  void FinishDoubleCtrlCPoll();
  void FinishAltDoubleClickPoll();
  void CancelPendingCapture();

  bool BackupClipboard();
  void RestoreClipboard();
  bool ReadClipboardUnicodeText(std::string* out_utf8);

  static LRESULT CALLBACK LowLevelKeyboardProc(int nCode,
                                               WPARAM wparam,
                                               LPARAM lparam);
  static LRESULT CALLBACK LowLevelMouseProc(int nCode,
                                            WPARAM wparam,
                                            LPARAM lparam);

  static HotkeyManager* instance_;

  HWND hwnd_ = nullptr;
  HWND flutter_view_hwnd_ = nullptr;
  SummonCallback on_summon_;
  LookupCallback on_lookup_;

  bool summon_registered_ = false;
  bool enable_double_ctrl_c_ = false;
  bool enable_alt_double_click_ = false;

  HHOOK keyboard_hook_ = nullptr;
  HHOOK mouse_hook_ = nullptr;

  // Double Ctrl+C detection state (UI thread only).
  bool ctrl_c_held_ = false;
  ULONGLONG last_ctrl_c_ms_ = 0;

  // Alt + Left Double-Click detection state (UI thread only).
  ULONGLONG last_alt_click_ms_ = 0;
  POINT last_alt_click_pt_{0, 0};
  bool pending_alt_dblclick_ = false;

  // Pending clipboard poll / restore state.
  enum class PendingMode { kNone, kDoubleCtrlC, kAltDblClickWaitCopy, kAltDblClickPoll };
  PendingMode pending_mode_ = PendingMode::kNone;
  DWORD pre_copy_seq_ = 0;
  int poll_ticks_ = 0;
  bool has_clipboard_backup_ = false;
  std::vector<ClipboardBlob> clipboard_backup_;
};

#endif  // RUNNER_HOTKEY_MANAGER_H_
