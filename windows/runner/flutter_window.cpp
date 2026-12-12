#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <optional>
#include <windowsx.h>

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

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.example.akoryy/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HWND hwnd = GetHandle();
        if (call.method_name() == "toggleFullscreen") {
          ToggleFullscreen();
          result->Success(flutter::EncodableValue(is_fullscreen_));
        } else if (call.method_name() == "startDrag") {
          if (hwnd && !is_fullscreen_) {
            ReleaseCapture();
            SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          }
          result->Success();
        } else if (call.method_name() == "minimize") {
          if (hwnd) ShowWindow(hwnd, SW_MINIMIZE);
          result->Success();
        } else if (call.method_name() == "toggleMaximize") {
          if (hwnd && !is_fullscreen_) {
            ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
          }
          result->Success(flutter::EncodableValue(hwnd && IsZoomed(hwnd) != 0));
        } else if (call.method_name() == "close") {
          if (hwnd) PostMessage(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else if (call.method_name() == "isMaximized") {
          result->Success(flutter::EncodableValue(hwnd && IsZoomed(hwnd) != 0));
        } else {
          result->NotImplemented();
        }
      });

  HWND hwnd = GetHandle();
  if (hwnd) {
    MARGINS margins = {0, 0, 1, 0};
    DwmExtendFrameIntoClientArea(hwnd, &margins);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
  }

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

void FlutterWindow::ToggleFullscreen() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;

  if (!is_fullscreen_) {
    saved_style_ = static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_STYLE));
    saved_ex_style_ = static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_EXSTYLE));
    saved_placement_.length = sizeof(WINDOWPLACEMENT);
    GetWindowPlacement(hwnd, &saved_placement_);

    MONITORINFO mi{sizeof(MONITORINFO)};
    if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                       &mi)) {
      is_fullscreen_ = true;
      if (IsZoomed(hwnd)) {
        ShowWindow(hwnd, SW_RESTORE);
      }
      MARGINS no_margins = {0, 0, 0, 0};
      DwmExtendFrameIntoClientArea(hwnd, &no_margins);
      SetWindowLongPtr(
          hwnd, GWL_STYLE,
          (saved_style_ & ~(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE)) | WS_POPUP);
      SetWindowLongPtr(
          hwnd, GWL_EXSTYLE,
          saved_ex_style_ & ~(WS_EX_DLGMODALFRAME | WS_EX_WINDOWEDGE |
                              WS_EX_CLIENTEDGE | WS_EX_STATICEDGE));
      SetWindowPos(hwnd, HWND_TOP, mi.rcMonitor.left, mi.rcMonitor.top,
                   mi.rcMonitor.right - mi.rcMonitor.left,
                   mi.rcMonitor.bottom - mi.rcMonitor.top,
                   SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
      if (flutter_controller_ && flutter_controller_->view()) {
        RECT client = GetClientArea();
        MoveWindow(flutter_controller_->view()->GetNativeWindow(),
                   client.left, client.top,
                   client.right - client.left, client.bottom - client.top,
                   TRUE);
      }
    }
  } else {
    is_fullscreen_ = false;
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ & ~WS_MAXIMIZE);
    SetWindowLongPtr(hwnd, GWL_EXSTYLE, saved_ex_style_);
    MARGINS margins = {0, 0, 1, 0};
    DwmExtendFrameIntoClientArea(hwnd, &margins);
    SetWindowPlacement(hwnd, &saved_placement_);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                     SWP_FRAMECHANGED);
  }
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
    case WM_NCCALCSIZE: {
      if (wparam == TRUE) {
        if (is_fullscreen_) {
          return 0;
        }
        auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        if (IsZoomed(hwnd)) {
          UINT dpi = GetDpiForWindow(hwnd);
          int frame_x = GetSystemMetricsForDpi(SM_CXFRAME, dpi) +
                        GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
          int frame_y = GetSystemMetricsForDpi(SM_CYFRAME, dpi) +
                        GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
          params->rgrc[0].left += frame_x;
          params->rgrc[0].right -= frame_x;
          params->rgrc[0].top += frame_y;
          params->rgrc[0].bottom -= frame_y;
        }
        return 0;
      }
      break;
    }
    case WM_NCHITTEST: {
      if (!is_fullscreen_ && !IsZoomed(hwnd)) {
        POINT pt = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
        RECT rc;
        GetWindowRect(hwnd, &rc);
        constexpr int border = 6;
        const bool left = pt.x >= rc.left && pt.x < rc.left + border;
        const bool right = pt.x <= rc.right && pt.x > rc.right - border;
        const bool top = pt.y >= rc.top && pt.y < rc.top + border;
        const bool bottom = pt.y <= rc.bottom && pt.y > rc.bottom - border;
        if (top && left) return HTTOPLEFT;
        if (top && right) return HTTOPRIGHT;
        if (bottom && left) return HTBOTTOMLEFT;
        if (bottom && right) return HTBOTTOMRIGHT;
        if (left) return HTLEFT;
        if (right) return HTRIGHT;
        if (top) return HTTOP;
        if (bottom) return HTBOTTOM;
      }
      break;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
