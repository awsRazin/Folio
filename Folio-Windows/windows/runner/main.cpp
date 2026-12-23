#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <winrt/base.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  HANDLE running = CreateMutexW(nullptr, FALSE, L"Local\\awsRazin.Folio.Desktop");
  if (running && GetLastError() == ERROR_ALREADY_EXISTS) {
    if (auto window = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Folio")) {
      if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
      SetForegroundWindow(window);
    }
    return EXIT_SUCCESS;
  }
  // Tear down the Flutter engine before releasing Windows Runtime services.
  winrt::init_apartment(winrt::apartment_type::single_threaded);
  {
    flutter::DartProject project(L"data");

    std::vector<std::string> command_line_arguments =
        GetCommandLineArguments();

    project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

    FlutterWindow window(project);
    Win32Window::Point origin(10, 10);
    RECT area{};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &area, 0);
    const double scale = GetDpiForSystem() / 96.0;
    const int width = static_cast<int>((area.right - area.left) / scale) - 30;
    const int height = static_cast<int>((area.bottom - area.top) / scale) - 40;
    Win32Window::Size size(width > 0 && width < 1280 ? width : 1280,
                           height > 0 && height < 800 ? height : 800);
    if (!window.Create(L"Folio", origin, size)) {
      return EXIT_FAILURE;
    }
    window.SetQuitOnClose(true);

    ::MSG msg;
    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }

  }
  winrt::clear_factory_cache();
  winrt::uninit_apartment();
  if (running) CloseHandle(running);
  return EXIT_SUCCESS;
}
