#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "start_diag.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // 1.54.0: Startprotokoll (%APPDATA%\\Die N8schicht\\N8 Client\\start.log) und Absturzfänger – so endet ein
  // missglückter Start nie mehr still, sondern mit einem Fenster, das den Grund nennt.
  start_diag::Init();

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
  Win32Window::Size size(1440, 900);
  if (!window.Create(L"N8 Client", origin, size)) {
    start_diag::Fail(L"Das Programmfenster bzw. die Flutter-Engine lie\u00df sich nicht anlegen.\n"
                     L"Meist fehlt der Ordner \u201edata\u201c neben n8_client.exe (ZIP ganz entpacken) oder "
                     L"der Grafiktreiber verweigert den Dienst.");
    return EXIT_FAILURE;
  }
  start_diag::Step(L"Fenster angelegt, warte auf erstes Bild");
  start_diag::ArmFirstFrameWatch(window.GetHandle(), 20000);
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
