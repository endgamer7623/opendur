import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// Samples screen pixels to the right of the sidebar every 2 seconds using
/// Win32 GetWindowRect (physical coords) + GetPixel.
/// Sets [isLightBackground] true when average brightness exceeds threshold.
/// No-op on non-Windows platforms.
class BackgroundSensorService {
  BackgroundSensorService._();
  static final instance = BackgroundSensorService._();

  final isLightBackground = ValueNotifier<bool>(false);

  Timer? _timer;

  static const double _lightThreshold = 0.72;
  static const double _darkThreshold = 0.60;

  void start() {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    _timer?.cancel();
    _sample();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _sample());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _sample() {
    try {
      // Find our window by title to get its physical screen rect.
      final titlePtr = 'DUR'.toNativeUtf16();
      final hwnd = FindWindow(nullptr, titlePtr);
      calloc.free(titlePtr);
      if (hwnd == 0) return;

      final rect = calloc<RECT>();
      GetWindowRect(hwnd, rect);
      final right = rect.ref.right;
      final top = rect.ref.top;
      final bottom = rect.ref.bottom;
      calloc.free(rect);

      // Sample just outside the right edge of the sidebar
      final sampleX = right + 8;
      final hdc = GetDC(0); // desktop DC — physical coordinates
      if (hdc == 0) return;

      double total = 0;
      int count = 0;

      for (final frac in [0.2, 0.4, 0.6, 0.8]) {
        final y = (top + (bottom - top) * frac).toInt();
        final colorref = GetPixel(hdc, sampleX, y);
        // CLR_INVALID = 0xFFFFFFFF (off-screen or error)
        if (colorref != 0xFFFFFFFF) {
          final r = colorref & 0xFF;
          final g = (colorref >> 8) & 0xFF;
          final b = (colorref >> 16) & 0xFF;
          total += (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;
          count++;
        }
      }

      ReleaseDC(0, hdc);

      if (count == 0) return;
      final avg = total / count;
      final wasLight = isLightBackground.value;
      final isLight = wasLight ? avg > _darkThreshold : avg > _lightThreshold;
      if (isLight != wasLight) isLightBackground.value = isLight;
    } catch (e) {
      debugPrint('🎨 [BgSensor] error: $e');
    }
  }
}
