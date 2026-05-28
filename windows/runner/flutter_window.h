#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/event_channel.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Platform channel for Win32 window-layer control (wallpaper mode).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> layer_channel_;

  // EventChannel that fires to Dart when the native notch window is clicked.
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> notch_event_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> notch_event_sink_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
