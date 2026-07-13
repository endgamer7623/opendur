#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>
#include <windowsx.h>

// MethodChannel support
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

// Removes the 1-pixel DWM border that Windows paints around frameless windows.
// Available on Windows 11 22H2+ (build 22621). Defined here so the project
// compiles against older SDKs that don't include it yet.
#ifndef DWMWA_BORDER_COLOR
#define DWMWA_BORDER_COLOR 34
#endif
#ifndef DWMWA_COLOR_NONE
#define DWMWA_COLOR_NONE 0xFFFFFFFE
#endif

// For removing rounded corners on Windows 11
#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      Scale(origin.x, scale_factor), Scale(origin.y, scale_factor),
      Scale(size.width, scale_factor), Scale(size.height, scale_factor),
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  // Remove the DWM border that persists even on frameless windows.
  COLORREF no_border = DWMWA_COLOR_NONE;
  DwmSetWindowAttribute(window_handle_, DWMWA_BORDER_COLOR,
                        &no_border, sizeof(no_border));

  return OnCreate();
}

bool Win32Window::Show() {
  return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_NCHITTEST: {
      if (wallpaper_mode_) {
        // Convert screen coords (physical) to logical pixels using DPI
        UINT dpi = GetDpiForWindow(window_handle_);
        double scale = dpi / 96.0;
        POINT pt = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
        ScreenToClient(window_handle_, &pt);
        int lx = static_cast<int>(pt.x / scale);
        int ly = static_cast<int>(pt.y / scale);
        for (const auto& z : interactive_zones_) {
          if (lx >= z.left && lx < z.right && ly >= z.top && ly < z.bottom) {
            return HTCLIENT;
          }
        }
        return HTTRANSPARENT;
      }
      break;
    }

    case WM_DESTROY:
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

bool Win32Window::notch_class_registered_ = false;

void Win32Window::SetWallpaperMode(std::vector<Zone> zones) {
  wallpaper_mode_ = true;
  interactive_zones_ = std::move(zones);
  // WS_EX_NOACTIVATE — window never steals keyboard focus; clicking through
  //                    HTTRANSPARENT areas leaves focus on the app beneath.
  // Do NOT add WS_EX_LAYERED here — window_manager already sets up DWM
  // transparency via backgroundColor:Colors.transparent; adding LWA_ALPHA
  // would make the whole window opaque and break that transparency.
  LONG ex_style = GetWindowLong(window_handle_, GWL_EXSTYLE);
  SetWindowLong(window_handle_, GWL_EXSTYLE, ex_style | WS_EX_NOACTIVATE);
  // NOT HWND_TOPMOST — the notch has its own separate HWND_TOPMOST window.
  // Using HWND_NOTOPMOST lets other app windows overlay the wallpaper widgets,
  // giving true wallpaper-widget behaviour instead of a fullscreen app.
  SetWindowPos(window_handle_, HWND_NOTOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void Win32Window::ExitWallpaperMode() {
  wallpaper_mode_ = false;
  interactive_zones_.clear();
  DestroyNotchWindow();
  // Remove no-activate style and restore normal z-order.
  LONG ex_style = GetWindowLong(window_handle_, GWL_EXSTYLE);
  SetWindowLong(window_handle_, GWL_EXSTYLE,
                ex_style & ~WS_EX_NOACTIVATE);
  SetWindowPos(window_handle_, HWND_NOTOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void Win32Window::CreateNotchWindow(int x, int y, int w, int h) {
  DestroyNotchWindow();

  // Register window class once.
  if (!notch_class_registered_) {
    WNDCLASSEX wc{};
    wc.cbSize        = sizeof(wc);
    wc.lpfnWndProc   = NotchWndProc;
    wc.hInstance     = GetModuleHandle(nullptr);
    wc.lpszClassName = L"OPENDUR_NOTCH";
    wc.hCursor       = LoadCursor(nullptr, IDC_HAND);
    wc.hbrBackground = nullptr;
    RegisterClassEx(&wc);
    notch_class_registered_ = true;
  }

  // Scale logical pixels → physical pixels using the main window's DPI.
  UINT dpi   = GetDpiForWindow(window_handle_);
  double sc  = dpi / 96.0;
  int px = static_cast<int>(x * sc);
  int py = static_cast<int>(y * sc);
  int pw = static_cast<int>(w * sc);
  int ph = static_cast<int>(h * sc);

  notch_hwnd_ = CreateWindowEx(
      WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW,
      L"OPENDUR_NOTCH",
      L"",
      WS_POPUP | WS_VISIBLE,
      px, py, pw, ph,
      nullptr, nullptr, GetModuleHandle(nullptr), nullptr);

  if (!notch_hwnd_) return;

  // Store Win32Window* so NotchWndProc can read live state and post WM_APP.
  SetWindowLongPtr(notch_hwnd_, GWLP_USERDATA,
                   reinterpret_cast<LONG_PTR>(this));

  // Remove rounded corners on the notch window - use rectangular region
  HRGN rgn = CreateRectRgn(0, 0, pw, ph);
  SetWindowRgn(notch_hwnd_, rgn, TRUE);
  // SetWindowRgn takes ownership of the region — do not DeleteObject(rgn).
}

void Win32Window::DestroyNotchWindow() {
  if (notch_hwnd_) {
    DestroyWindow(notch_hwnd_);
    notch_hwnd_ = nullptr;
  }
}

void Win32Window::UpdateNotchDisplay(bool is_listening, double sound_level,
                                     const wchar_t* text) {
  notch_is_listening_ = is_listening;
  notch_sound_level_  = sound_level;
  if (text) wcsncpy_s(notch_text_, text, 255);
  if (notch_hwnd_) InvalidateRect(notch_hwnd_, nullptr, FALSE);
}

void Win32Window::HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& method_call,
                                   std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto method = method_call.method_name();

  if (method == "removeRoundedCorners") {
    const auto* args = std::get_if<flutter::EncodableMap>(method_call.arguments());
    if (args) {
      auto width_it = args->find(flutter::EncodableValue("width"));
      auto height_it = args->find(flutter::EncodableValue("height"));
      
      if (width_it != args->end() && height_it != args->end()) {
        // Remove rounded corners using DWM API on Windows 11
        DWORD corner_pref = DWMWCP_DONOTROUND; // 1 = Don't round the window corners
        DwmSetWindowAttribute(window_handle_, DWMWA_WINDOW_CORNER_PREFERENCE,
                              &corner_pref, sizeof(corner_pref));
        
        result->Success(flutter::EncodableValue(true));
      } else {
        result->Error("Invalid arguments", "Missing 'width' or 'height'");
      }
    } else {
      result->Error("Invalid arguments", "Expected map with 'width' and 'height'");
    }
  } 
  else if (method == "resetWindowRegion") {
    // Reset to default (allow rounded corners again)
    DWORD corner_pref = DWMWCP_DEFAULT; // 0 = Default (let Windows decide)
    DwmSetWindowAttribute(window_handle_, DWMWA_WINDOW_CORNER_PREFERENCE,
                          &corner_pref, sizeof(corner_pref));
    result->Success(flutter::EncodableValue(true));
  }
  else {
    result->NotImplemented();
  }
}

LRESULT CALLBACK Win32Window::NotchWndProc(HWND hwnd,
                                            UINT msg,
                                            WPARAM wp,
                                            LPARAM lp) noexcept {
  switch (msg) {
    case WM_ERASEBKGND:
      return 1;

    case WM_PAINT: {
      Win32Window* self = reinterpret_cast<Win32Window*>(
          GetWindowLongPtr(hwnd, GWLP_USERDATA));

      PAINTSTRUCT ps;
      HDC hdc = BeginPaint(hwnd, &ps);
      RECT rc;
      GetClientRect(hwnd, &rc);
      int W = rc.right, H = rc.bottom;

      // ── Background (AppColors.durDark = RGB(13,15,20)) ─────────────────
      HBRUSH bg = CreateSolidBrush(RGB(13, 15, 20));
      FillRect(hdc, &rc, bg);
      DeleteObject(bg);

      if (self && W > 20 && H > 6) {
        bool listening = self->notch_is_listening_;
        double level   = self->notch_sound_level_;
        int cx = 10;        // running x cursor
        int cy = H / 2;     // vertical centre

        // ── Status dot ───────────────────────────────────────────────────
        COLORREF dot_col = listening ? RGB(75, 192, 113) : RGB(80, 80, 100);
        HBRUSH dot_br = CreateSolidBrush(dot_col);
        HPEN   dot_pn = CreatePen(PS_NULL, 0, dot_col);
        auto* ob = (HBRUSH)SelectObject(hdc, dot_br);
        auto* op = (HPEN)SelectObject(hdc, dot_pn);
        int r = H / 7;  if (r < 2) r = 2;
        Ellipse(hdc, cx - r, cy - r, cx + r + 1, cy + r + 1);
        SelectObject(hdc, ob); SelectObject(hdc, op);
        DeleteObject(dot_br); DeleteObject(dot_pn);
        cx += r * 2 + 6;

        // ── Text ("DUR" / transcript) ─────────────────────────────────────
        // Reserve right side for bars (5 bars × 5px + padding ≈ 40px)
        int text_right = W - 42;
        if (text_right > cx + 4) {
          int fh = -(H * 10 / 17);  // ~59% of height as font em
          HFONT font = CreateFont(fh, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE,
                                  DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                                  CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                                  DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
          HFONT of = (HFONT)SelectObject(hdc, font);
          SetBkMode(hdc, TRANSPARENT);
          // Gold when idle, white when listening — mirrors Flutter widget
          SetTextColor(hdc, listening ? RGB(220, 220, 220) : RGB(200, 155, 40));
          RECT tr = {cx, 0, text_right, H};
          DrawText(hdc, self->notch_text_, -1, &tr,
                   DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
          SelectObject(hdc, of);
          DeleteObject(font);
        }

        // ── Waveform bars ─────────────────────────────────────────────────
        // 5 bars; bar heights vary with sound level and bar index offset.
        static const double kOffsets[5] = {0.0, 0.4, 0.7, 0.2, 0.5};
        int bar_w = 3, bar_gap = 2;
        int bar_x = W - (5 * (bar_w + bar_gap)) - 6;
        for (int i = 0; i < 5; i++) {
          double frac = listening
              ? (0.25 + 0.75 * level * (0.6 + 0.4 * kOffsets[i]))
              : 0.12;
          if (frac > 1.0) frac = 1.0;
          int bh = static_cast<int>(frac * (H - 6));
          if (bh < 3) bh = 3;
          int by = (H - bh) / 2;
          COLORREF bc = listening ? RGB(75, 192, 113) : RGB(70, 70, 90);
          HBRUSH bb = CreateSolidBrush(bc);
          RECT br2 = {bar_x, by, bar_x + bar_w, by + bh};
          FillRect(hdc, &br2, bb);
          DeleteObject(bb);
          bar_x += bar_w + bar_gap;
        }
      }

      EndPaint(hwnd, &ps);
      return 0;
    }

    case WM_LBUTTONDOWN: {
      Win32Window* self = reinterpret_cast<Win32Window*>(
          GetWindowLongPtr(hwnd, GWLP_USERDATA));
      if (self) PostMessage(self->window_handle_, WM_APP, 0, 0);
      return 0;
    }
  }
  return DefWindowProc(hwnd, msg, wp, lp);
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}