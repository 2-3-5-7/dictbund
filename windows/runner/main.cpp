#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>
#include <vector>

#include "flutter_window.h"
#include "hotkey_manager.h"
#include "replace_command.h"
#include "utils.h"

namespace {

constexpr const wchar_t kSingleInstanceMutex[] =
    L"Local\\org.dictbund.DictBund.SingleInstance";

std::string ExtractLookupArgument(const std::vector<std::string>& args) {
  for (size_t i = 0; i < args.size(); ++i) {
    const std::string& arg = args[i];
    if (arg == "--lookup" && i + 1 < args.size()) {
      return args[i + 1];
    }
    constexpr const char kPrefix[] = "--lookup=";
    if (arg.rfind(kPrefix, 0) == 0) {
      return arg.substr(sizeof(kPrefix) - 1);
    }
  }
  return {};
}

bool ForwardToExistingInstance(const std::string& lookup_text) {
  HWND existing = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"DictBund");
  if (!existing) return false;

  DWORD pid = 0;
  GetWindowThreadProcessId(existing, &pid);
  if (pid != 0) {
    AllowSetForegroundWindow(pid);
  }

  COPYDATASTRUCT cds{};
  if (!lookup_text.empty()) {
    cds.dwData = kCopyDataLookup;
    cds.cbData = static_cast<DWORD>(lookup_text.size());
    cds.lpData = const_cast<char*>(lookup_text.data());
  } else {
    cds.dwData = kCopyDataSummon;
    cds.cbData = 0;
    cds.lpData = nullptr;
  }
  SendMessageTimeoutW(existing, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&cds),
                      SMTO_ABORTIFHUNG, 2000, nullptr);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (RunReplaceCommand()) return EXIT_SUCCESS;

  std::vector<std::string> command_line_arguments = GetCommandLineArguments();

  HANDLE mutex = CreateMutexW(nullptr, TRUE, kSingleInstanceMutex);
  if (mutex != nullptr && GetLastError() == ERROR_ALREADY_EXISTS) {
    const std::string lookup = ExtractLookupArgument(command_line_arguments);
    if (ForwardToExistingInstance(lookup)) {
      CloseHandle(mutex);
      return EXIT_SUCCESS;
    }
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"DictBund", origin, size)) {
    if (mutex) CloseHandle(mutex);
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (mutex) {
    ReleaseMutex(mutex);
    CloseHandle(mutex);
  }
  return EXIT_SUCCESS;
}
