#include "replace_command.h"

#include <windows.h>
#include <shellapi.h>

#include <cstdlib>
#include <filesystem>
#include <string>
#include <system_error>
#include <vector>

namespace {

namespace fs = std::filesystem;

constexpr DWORD kExitLimitMs = 30000;
constexpr int kMoveTries = 50;
constexpr DWORD kRetryMs = 200;

fs::path ProgramPath() {
  std::wstring path(32768, L'\0');
  path.resize(::GetModuleFileNameW(nullptr, path.data(),
                                   static_cast<DWORD>(path.size())));
  return path;
}

bool WaitForExit(DWORD pid) {
  HANDLE process = ::OpenProcess(SYNCHRONIZE, FALSE, pid);
  if (process == nullptr) return true;  // It has already ended.
  const bool ended = ::WaitForSingleObject(process, kExitLimitMs) ==
                     WAIT_OBJECT_0;
  ::CloseHandle(process);
  return ended;
}

// Virus scanners may hold a file for a moment.
bool Move(const fs::path& from, const fs::path& to) {
  for (int i = 0; i < kMoveTries; ++i) {
    std::error_code error;
    fs::rename(from, to, error);
    if (!error) return true;
    ::Sleep(kRetryMs);
  }
  return false;
}

// Moves everything in |fresh| to |app|, and what it replaces to |old|. Other
// files in |app| are left alone.
bool Replace(const fs::path& fresh, const fs::path& app, const fs::path& old) {
  std::error_code error;
  std::vector<fs::path> names;
  fs::directory_iterator entry(fresh, error);
  for (; !error && entry != fs::directory_iterator(); entry.increment(error)) {
    names.push_back(entry->path().filename());
  }
  if (error || names.empty()) return false;
  fs::create_directory(old, error);
  if (error) return false;

  std::vector<fs::path> removed;
  std::vector<fs::path> added;
  bool done = true;
  for (const fs::path& name : names) {
    const bool exists = fs::exists(app / name, error);
    if (error || (exists && !Move(app / name, old / name))) {
      done = false;
      break;
    }
    if (exists) removed.push_back(name);
    if (!Move(fresh / name, app / name)) {
      done = false;
      break;
    }
    added.push_back(name);
  }
  if (done) return true;
  for (const fs::path& name : added) Move(app / name, fresh / name);
  for (const fs::path& name : removed) Move(old / name, app / name);
  return false;
}

void Open(const fs::path& program) {
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  std::wstring command = L"\"" + program.wstring() + L"\"";
  if (::CreateProcessW(program.c_str(), command.data(), nullptr, nullptr,
                       FALSE, 0, nullptr, program.parent_path().c_str(),
                       &startup, &process)) {
    ::AllowSetForegroundWindow(process.dwProcessId);
    ::CloseHandle(process.hThread);
    ::CloseHandle(process.hProcess);
  }
}

void TellFailure() {
  const bool chinese =
      PRIMARYLANGID(::GetUserDefaultUILanguage()) == LANG_CHINESE;
  // In Chinese: "The update failed. The old version has been kept."
  ::MessageBoxW(nullptr,
                chinese ? L"\u66F4\u65B0\u5931\u8D25\uFF0C"
                          L"\u5DF2\u4FDD\u7559\u65E7\u7248\u672C\u3002"
                        : L"The update failed. The old version has been kept.",
                L"DictBund", MB_OK | MB_ICONWARNING | MB_SETFOREGROUND);
}

}  // namespace

bool RunReplaceCommand() {
  int count = 0;
  wchar_t** arguments = ::CommandLineToArgvW(::GetCommandLineW(), &count);
  if (arguments == nullptr) return false;
  const bool asked = count == 3 && std::wstring(arguments[1]) == L"--replace";
  const DWORD pid = asked ? ::wcstoul(arguments[2], nullptr, 10) : 0;
  ::LocalFree(arguments);
  if (!asked) return false;

  const fs::path program = ProgramPath();
  const fs::path fresh = program.parent_path();
  const fs::path update = fresh.parent_path();
  const fs::path app = update.parent_path();
  // Only from where the app unpacks it, or it would move other files.
  if (update.filename() != L".update") return true;

  const bool done = WaitForExit(pid) && Replace(fresh, app, update / L"old");
  if (!done) TellFailure();
  Open(app / program.filename());
  // The program that runs here has moved to |app| by now. After a failure it
  // is still in this folder, which the next update removes.
  std::error_code error;
  if (done) fs::remove_all(update, error);
  return true;
}
