#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "single_instance.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  // One Pulse per session. The handle is kept until exit; Windows releases
  // it with the process. If the mutex cannot be created, Pulse still starts.
  HANDLE instance_mutex =
      ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutexName);
  if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    // A Windows sign-in launch (--background) must not pop the running
    // window up; anything else is the user asking for Pulse.
    const bool background_launch =
        std::find(command_line_arguments.begin(), command_line_arguments.end(),
                  "--background") != command_line_arguments.end();
    const UINT activate = PulseActivateMessage();
    if (!background_launch && activate != 0) {
      // This process was just started by the user, so it may hand the
      // foreground to the running Pulse.
      ::AllowSetForegroundWindow(ASFW_ANY);
      ::PostMessageW(HWND_BROADCAST, activate, 0, 0);
    }
    ::CloseHandle(instance_mutex);
    return EXIT_SUCCESS;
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

  // Draw with Skia, as before Flutter 3.47. Impeller, the default on Windows
  // since then, takes about 15 MB more while Pulse is idle and goes past the
  // limit of 150 MB (AGENTS.md). Measure again before removing this line.
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1440, 900);
  if (!window.Create(L"Pulse Diagnostics", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) ::CloseHandle(instance_mutex);
  return EXIT_SUCCESS;
}
