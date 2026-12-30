#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Reserve the session before creating the Flutter engine or the tray icon.
  HANDLE single_instance = CreateMutexW(
      nullptr, FALSE, L"Local\\Snapora.Desktop.6DE214C3-2980-4AE5-8D96-36D9BC931568");
  if (!single_instance) return EXIT_FAILURE;
  const bool running = GetLastError() == ERROR_ALREADY_EXISTS;
  // Keep compatibility with an earlier build that only has a window.
  HWND other = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Snapora");
  if (running || other) {
    CloseHandle(single_instance);
    if (wcsstr(command_line, L"--tray")) return 0;
    for (int attempt = 0; !other && attempt < 100; ++attempt) {
      Sleep(50);
      other = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Snapora");
    }
    if (other) {
      ShowWindowAsync(other, IsIconic(other) ? SW_RESTORE : SW_SHOW);
      SetForegroundWindow(other);
    }
    return 0;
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

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(524, 504);
  if (!window.Create(L"Snapora", origin, size)) {
    CloseHandle(single_instance);
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  CloseHandle(single_instance);
  return EXIT_SUCCESS;
}
