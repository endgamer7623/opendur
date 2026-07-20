import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// Watches for any OTHER top-level window being maximized (the user
/// maximizing Chrome, a game, VS Code, whatever) so the sidebar can shrink
/// out of the way down to just the arch pill.
///
/// Polls every second via Win32 GetForegroundWindow + IsZoomed — matches the
/// existing pattern in BackgroundSensorService rather than a native
/// SetWinEventHook, since this codebase already leans on Win32-via-FFI
/// polling for exactly this class of "what's happening on screen" signal,
/// and a poll avoids adding any windows/runner/*.cpp changes (which would
/// need a full cold rebuild).
/// No-op on non-Windows platforms.
class ForeignWindowWatcher {
  ForeignWindowWatcher._();
  static final instance = ForeignWindowWatcher._();

  final isForeignMaximized = ValueNotifier<bool>(false);

  Timer? _timer;
  int _ownHwnd = 0;

  void start() {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    _timer?.cancel();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _check() {
    try {
      if (_ownHwnd == 0) {
        // Runtime window title is "DUR" (confirmed via the actual running
        // process's MainWindowTitle) — window_manager overrides whatever
        // main.cpp's initial CreateWindow call set, so that's what matches
        // here, not the "opendur" passed to Win32Window::Create().
        final titlePtr = 'DUR'.toNativeUtf16();
        _ownHwnd = FindWindow(nullptr, titlePtr);
        calloc.free(titlePtr);
        if (_ownHwnd == 0) return; // window not created yet — retry next tick
      }

      final fg = GetForegroundWindow();
      final maximized = fg != 0 && fg != _ownHwnd && IsZoomed(fg) != 0;
      if (maximized != isForeignMaximized.value) {
        isForeignMaximized.value = maximized;
      }
    } catch (e) {
      debugPrint('🪟 [ForeignWindowWatcher] error: $e');
    }
  }
}
