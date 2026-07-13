#ifndef RUNNER_WIN32_WINDOW_H_
#define RUNNER_WIN32_WINDOW_H_

#include <windows.h>

#include <functional>
#include <memory>
#include <string>
#include <vector>

// Forward declarations for Flutter method channel types
namespace flutter {
class EncodableValue;
template <typename T>
class MethodCall;
template <typename T>
class MethodResult;
}  // namespace flutter

// A class abstraction for a high DPI-aware Win32 Window. Intended to be
// inherited from by classes that wish to specialize with custom
// rendering and input handling
class Win32Window {
 public:
  struct Point {
    unsigned int x;
    unsigned int y;
    Point(unsigned int x, unsigned int y) : x(x), y(y) {}
  };

  struct Size {
    unsigned int width;
    unsigned int height;
    Size(unsigned int width, unsigned int height)
        : width(width), height(height) {}
  };

  // A logical-pixel rectangle used for wallpaper-mode click-through zones.
  struct Zone {
    int left, top, right, bottom;
  };

  Win32Window();
  virtual ~Win32Window();

  // Creates a win32 window with |title| that is positioned and sized using
  // |origin| and |size|. New windows are created on the default monitor. Window
  // sizes are specified to the OS in physical pixels, hence to ensure a
  // consistent size this function will scale the inputted width and height as
  // as appropriate for the default monitor. The window is invisible until
  // |Show| is called. Returns true if the window was created successfully.
  bool Create(const std::wstring& title, const Point& origin, const Size& size);

  // Show the current window. Returns true if the window was successfully shown.
  bool Show();

  // Release OS resources associated with window.
  void Destroy();

  // Inserts |content| into the window tree.
  void SetChildContent(HWND content);

  // Returns the backing Window handle to enable clients to set icon and other
  // window properties. Returns nullptr if the window has been destroyed.
  HWND GetHandle();

  // If true, closing this window will quit the application.
  void SetQuitOnClose(bool quit_on_close);

  // Return a RECT representing the bounds of the current client area.
  RECT GetClientArea();

  // Wallpaper mode: register interactive zones and enable per-zone HTTRANSPARENT.
  // |zones| are in logical (device-independent) pixels.
  void SetWallpaperMode(std::vector<Zone> zones);

  // Restore normal z-order and disable per-zone hit-testing.
  void ExitWallpaperMode();

  // Create a separate HWND_TOPMOST native notch window so the notch stays
  // above all other windows while the main Flutter window is non-topmost.
  // Coordinates are in logical pixels; scaled to physical by DPI.
  void CreateNotchWindow(int x, int y, int w, int h);

  // Destroy the native notch window if it exists.
  void DestroyNotchWindow();

  // Update the notch display state (listening indicator, sound level, text).
  // Called from the platform channel; triggers a repaint of the notch window.
  void UpdateNotchDisplay(bool is_listening, double sound_level,
                          const wchar_t* text);

  // Handle method channel calls from Flutter.
  // Using EncodableValue for the result type.
  void HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& method_call,
                        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

 protected:
  // Processes and route salient window messages for mouse handling,
  // size change and DPI. Delegates handling of these to member overloads that
  // inheriting classes can handle.
  virtual LRESULT MessageHandler(HWND window,
                                 UINT const message,
                                 WPARAM const wparam,
                                 LPARAM const lparam) noexcept;

  // Called when CreateAndShow is called, allowing subclass window-related
  // setup. Subclasses should return false if setup fails.
  virtual bool OnCreate();

  // Called when Destroy is called.
  virtual void OnDestroy();

 private:
  friend class WindowClassRegistrar;

  // OS callback called by message pump. Handles the WM_NCCREATE message which
  // is passed when the non-client area is being created and enables automatic
  // non-client DPI scaling so that the non-client area automatically
  // responds to changes in DPI. All other messages are handled by
  // MessageHandler.
  static LRESULT CALLBACK WndProc(HWND const window,
                                  UINT const message,
                                  WPARAM const wparam,
                                  LPARAM const lparam) noexcept;

  // Retrieves a class instance pointer for |window|
  static Win32Window* GetThisFromHandle(HWND const window) noexcept;

  // Update the window frame's theme to match the system theme.
  static void UpdateTheme(HWND const window);

  bool quit_on_close_ = false;

  // window handle for top level window.
  HWND window_handle_ = nullptr;

  // window handle for hosted content.
  HWND child_content_ = nullptr;

  // Wallpaper mode state
  bool wallpaper_mode_ = false;
  std::vector<Zone> interactive_zones_;

  // Separate HWND_TOPMOST native window that renders only the notch so it
  // remains above all other app windows while the main Flutter window is
  // non-topmost.
  HWND notch_hwnd_ = nullptr;
  static bool notch_class_registered_;

  // Display state for the native notch window — updated via UpdateNotchDisplay.
  bool   notch_is_listening_  = false;
  double notch_sound_level_   = 0.0;
  wchar_t notch_text_[256]    = L"DUR";

  // WndProc for the native notch window.
  static LRESULT CALLBACK NotchWndProc(HWND hwnd,
                                        UINT msg,
                                        WPARAM wp,
                                        LPARAM lp) noexcept;
};

#endif  // RUNNER_WIN32_WINDOW_H_