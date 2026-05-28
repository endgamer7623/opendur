#include "flutter_window.h"

#include <optional>
#include <vector>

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // ── opendur/window_layer platform channel ────────────────────────────────
  layer_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "opendur/window_layer",
          &flutter::StandardMethodCodec::GetInstance());

  layer_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

        if (call.method_name() == "setWallpaperMode") {
          std::vector<Win32Window::Zone> zones;
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            auto it = args->find(flutter::EncodableValue("zones"));
            if (it != args->end()) {
              const auto* list =
                  std::get_if<flutter::EncodableList>(&it->second);
              if (list) {
                for (const auto& item : *list) {
                  const auto* m =
                      std::get_if<flutter::EncodableMap>(&item);
                  if (!m) continue;
                  Win32Window::Zone z{};
                  auto get_int = [&](const char* key) -> int {
                    auto ki = m->find(flutter::EncodableValue(key));
                    if (ki == m->end()) return 0;
                    if (auto* iv = std::get_if<int>(&ki->second))
                      return *iv;
                    if (auto* dv = std::get_if<double>(&ki->second))
                      return static_cast<int>(*dv);
                    return 0;
                  };
                  z.left   = get_int("left");
                  z.top    = get_int("top");
                  z.right  = get_int("right");
                  z.bottom = get_int("bottom");
                  zones.push_back(z);
                }
              }
            }
          }
          SetWallpaperMode(std::move(zones));
          result->Success(flutter::EncodableValue(true));

        } else if (call.method_name() == "exitWallpaperMode") {
          ExitWallpaperMode();
          result->Success();

        } else if (call.method_name() == "createNotchWindow") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            auto get_int = [&](const char* key) -> int {
              auto ki = args->find(flutter::EncodableValue(key));
              if (ki == args->end()) return 0;
              if (auto* iv = std::get_if<int>(&ki->second)) return *iv;
              if (auto* dv = std::get_if<double>(&ki->second))
                return static_cast<int>(*dv);
              return 0;
            };
            CreateNotchWindow(get_int("x"), get_int("y"),
                              get_int("w"), get_int("h"));
          }
          result->Success(flutter::EncodableValue(true));

        } else if (call.method_name() == "destroyNotchWindow") {
          DestroyNotchWindow();
          result->Success();

        } else if (call.method_name() == "updateNotchState") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            bool is_listening = false;
            double sound_level = 0.0;
            std::wstring text = L"DUR";

            auto it_l = args->find(flutter::EncodableValue("isListening"));
            if (it_l != args->end()) {
              if (auto* bv = std::get_if<bool>(&it_l->second))
                is_listening = *bv;
            }
            auto it_sl = args->find(flutter::EncodableValue("soundLevel"));
            if (it_sl != args->end()) {
              if (auto* dv = std::get_if<double>(&it_sl->second))
                sound_level = *dv;
            }
            auto it_t = args->find(flutter::EncodableValue("text"));
            if (it_t != args->end()) {
              if (auto* sv = std::get_if<std::string>(&it_t->second)) {
                // Convert UTF-8 string to wide string
                int len = MultiByteToWideChar(CP_UTF8, 0,
                    sv->c_str(), -1, nullptr, 0);
                if (len > 0 && len <= 255) {
                  text.resize(len);
                  MultiByteToWideChar(CP_UTF8, 0, sv->c_str(), -1,
                      text.data(), len);
                  text.resize(len - 1);  // trim null terminator
                }
              }
            }
            UpdateNotchDisplay(is_listening, sound_level, text.c_str());
          }
          result->Success();

        } else {
          result->NotImplemented();
        }
      });

  // EventChannel: fires "notch_click" to Dart when the native notch window
  // receives WM_LBUTTONDOWN (which PostMessages WM_APP to this window).
  notch_event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "opendur/notch_events",
          &flutter::StandardMethodCodec::GetInstance());

  auto notch_handler =
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue*,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&&
                     events)
              -> std::unique_ptr<
                  flutter::StreamHandlerError<flutter::EncodableValue>> {
            notch_event_sink_ = std::move(events);
            return nullptr;
          },
          [this](const flutter::EncodableValue*)
              -> std::unique_ptr<
                  flutter::StreamHandlerError<flutter::EncodableValue>> {
            notch_event_sink_.reset();
            return nullptr;
          });
  notch_event_channel_->SetStreamHandler(std::move(notch_handler));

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
    notch_event_sink_.reset();
    notch_event_channel_.reset();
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
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;

    case WM_APP:
      // Native notch window was clicked — fire Dart EventChannel event.
      if (notch_event_sink_) {
        notch_event_sink_->Success(flutter::EncodableValue("notch_click"));
      }
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
