#include "flutter_window.h"

#include <optional>
#include <flutter/method_result_functions.h>

#include "flutter/generated_plugin_registrant.h"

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
  files_ = RegisterFiles(flutter_controller_->engine()->messenger(), GetHandle());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    if (files_) CloseFiles(GetHandle());
    files_.reset();
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Flush the editor's debounce timer before the engine sees WM_CLOSE.
  constexpr UINT kFlushed = WM_APP + 114;
  if (message == WM_CLOSE && files_) {
    if (!closing_) {
      closing_ = true;
      using Value = flutter::EncodableValue;
      auto reply = std::make_unique<flutter::MethodResultFunctions<Value>>(
          [hwnd](const Value* value) {
            const auto* ok = value ? std::get_if<bool>(value) : nullptr;
            PostMessageW(hwnd, WM_APP + 114, ok && *ok, 0);
          },
          [hwnd](const std::string&, const std::string&, const Value*) {
            PostMessageW(hwnd, WM_APP + 114, FALSE, 0);
          },
          [hwnd]() { PostMessageW(hwnd, WM_APP + 114, TRUE, 0); });
      files_->InvokeMethod("flush", nullptr, std::move(reply));
    }
    return 0;
  }
  if (message == kFlushed && closing_) {
    closing_ = false;
    if (!wparam && MessageBoxW(hwnd, L"Folio could not save your latest edits. Close anyway?",
        L"Folio", MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2) != IDYES) return 0;
    DestroyWindow(hwnd);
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
    case WM_DROPFILES:
      if (files_) ReceiveDrop(*files_, wparam);
      return 0;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
