import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Platform channel wrapper for Win32 window-layer control.
///
/// setWallpaperMode — registers interactive zones; transparent areas click-through.
/// exitWallpaperMode — removes zones and restores normal z-order.
class WindowLayerHelper {
  WindowLayerHelper._();

  static const _ch = MethodChannel('opendur/window_layer');

  /// Tell the Win32 window which rectangular regions should receive mouse
  /// events. Pixels outside every zone return HTTRANSPARENT, so clicks pass
  /// through to underlying windows.
  ///
  /// [zones] are in logical (device-independent) pixels; the native side
  /// converts using GetDpiForWindow.
  static Future<void> setWallpaperMode(List<Rect> zones) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _ch.invokeMethod<void>('setWallpaperMode', {
        'zones': zones
            .map((r) => {
                  'left': r.left.toInt(),
                  'top': r.top.toInt(),
                  'right': r.right.toInt(),
                  'bottom': r.bottom.toInt(),
                })
            .toList(),
      });
      debugPrint('🔄 [AppMode] setWallpaperMode zones=${zones.length}');
    } catch (e) {
      debugPrint('🔄 [AppMode] setWallpaperMode channel error: $e');
    }
  }

  /// Restore normal HWND_NOTOPMOST z-order and clear zone hit-testing.
  static Future<void> exitWallpaperMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _ch.invokeMethod<void>('exitWallpaperMode');
      debugPrint('🔄 [AppMode] exitWallpaperMode');
    } catch (e) {
      debugPrint('🔄 [AppMode] exitWallpaperMode channel error: $e');
    }
  }

  /// Create a separate HWND_TOPMOST native window covering only the notch
  /// rectangle so the notch is always visible above other apps while the
  /// main Flutter window stays non-topmost.
  ///
  /// [r] is in logical (device-independent) pixels.
  static Future<void> createNotchWindow(Rect r) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _ch.invokeMethod<void>('createNotchWindow', {
        'x': r.left.toInt(),
        'y': r.top.toInt(),
        'w': r.width.toInt(),
        'h': r.height.toInt(),
      });
      debugPrint('🔄 [AppMode] createNotchWindow ${r.width.toInt()}×${r.height.toInt()} @(${r.left.toInt()},${r.top.toInt()})');
    } catch (e) {
      debugPrint('🔄 [AppMode] createNotchWindow error: $e');
    }
  }

  /// Push listening state, sound level, and display text to the native notch
  /// window so it can repaint and mirror the Flutter WallpaperNotch widget.
  static Future<void> updateNotchState({
    required bool isListening,
    required double soundLevel,
    required String text,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _ch.invokeMethod<void>('updateNotchState', {
        'isListening': isListening,
        'soundLevel': soundLevel,
        'text': text,
      });
    } catch (_) {}
  }

  /// Destroy the native notch window created by [createNotchWindow].
  static Future<void> destroyNotchWindow() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _ch.invokeMethod<void>('destroyNotchWindow');
      debugPrint('🔄 [AppMode] destroyNotchWindow');
    } catch (e) {
      debugPrint('🔄 [AppMode] destroyNotchWindow error: $e');
    }
  }
}
