import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

/// Centralises all window_manager calls for mode transitions.
/// All methods are no-ops on non-Windows platforms.
class WindowManagerHelper {
  WindowManagerHelper._();

  // ── MethodChannel for native window operations ───────────────────────────
  static const _channel = MethodChannel('opendur/window_region');

  // ── Unified sidebar ───────────────────────────────────────────────────────
  // 280×520 logical pixels ≈ 6.1" diagonal at 96 DPI (100% Windows scaling).
  static const _sidebarW = 280.0;
  static const _sidebarH = 520.0;

  // ── Finance panel (expanded) ──────────────────────────────────────────────
  // Matches the existing Mode 1 design size so all finance screens render
  // at the scale they were built for.
  static const _financeW = 390.0;
  static const _financeH = 844.0;

  // ── Idle mode (Dynamic Island) ───────────────────────────────────────────
  // Small pill shape for the dynamic island.
  static const _idleW = 280.0;
  static const _idleH = 35.0;

  // Vertical offset from the top of the screen for both sidebar and finance panel.
  static const _topOffset = 180.0;

  /// Set window region to remove rounded corners (native Win32).
  /// Only works on Windows.
  static Future<void> _removeRoundedCorners(double width, double height) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _channel.invokeMethod('removeRoundedCorners', {
        'width': width.toInt(),
        'height': height.toInt(),
      });
      debugPrint(
        '🔄 [Window] Removed rounded corners for ${width.toInt()}×${height.toInt()}',
      );
    } catch (e) {
      debugPrint('🔄 [Window] _removeRoundedCorners error: $e');
    }
  }

  /// Reset window region to default (restore rounded corners).
  static Future<void> _resetWindowRegion() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _channel.invokeMethod('resetWindowRegion');
      debugPrint('🔄 [Window] Reset window region');
    } catch (e) {
      debugPrint('🔄 [Window] _resetWindowRegion error: $e');
    }
  }

  /// Unified sidebar: 280×520, always-on-top, no title bar, left edge of screen.
  static Future<void> setUnifiedMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint(
      '🔄 [Window] → unified sidebar (${_sidebarW.toInt()}×${_sidebarH.toInt()})',
    );
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setResizable(false);
      await windowManager.setSize(const Size(_sidebarW, _sidebarH));
      await windowManager.setPosition(const Offset(0, _topOffset));
      await windowManager.setBackgroundColor(Colors.transparent);
      await windowManager.setOpacity(0.9);
      await windowManager.setHasShadow(false);
      await windowManager.setSkipTaskbar(false);
      await _resetWindowRegion(); // Restore rounded corners if previously removed
    } catch (e) {
      debugPrint('🔄 [Window] setUnifiedMode error: $e');
    }
  }

  /// Dynamic Island: 280×35, positioned at top center of screen.
  /// This creates a native overlay window that acts as the Dynamic Island.
  static Future<void> setIdleMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint(
      '🔄 [Window] → dynamic island (${_idleW.toInt()}×${_idleH.toInt()})',
    );
    try {
      // Set window to be a native overlay with no title bar
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);

      // Set size and position
      await windowManager.setSize(const Size(_idleW, _idleH));
      await _positionTopLeft();

      // Make it always on top
      await windowManager.setAlwaysOnTop(true);

      // Set background to dark with some transparency for glass effect
      await windowManager.setBackgroundColor(
        const Color.fromARGB(220, 22, 22, 22),
      );

      // No shadow
      await windowManager.setHasShadow(false);

      // Hide from taskbar
      await windowManager.setSkipTaskbar(true);

      // Make it resizable false
      await windowManager.setResizable(false);

      // Set opacity to fully opaque (the background color handles transparency)
      await windowManager.setOpacity(1.0);

      // Ensure it stays on top of other windows
      await windowManager.setAlwaysOnTop(true);

      // Remove rounded corners using native Win32 API
      await _removeRoundedCorners(_idleW, _idleH);
    } catch (e) {
      debugPrint('🔄 [Window] setIdleMode error: $e');
    }
  }

  //// Position the window at the top-left corner of the primary display.
  static Future<void> _positionTopLeft() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await windowManager.setPosition(Offset.zero);
      debugPrint('🔄 [Window] Dynamic island positioned at (0, 0)');
    } catch (e) {
      debugPrint('🔄 [Window] _positionTopLeft error: $e');
    }
  }

  /// Finance panel expanded: 390×844, always-on-top, no title bar.
  /// Positioned at y=0 (top of screen) so the full panel is always visible
  /// regardless of where the sidebar sits.
  static Future<void> setUnifiedFinanceMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint(
      '🔄 [Window] → finance panel (${_financeW.toInt()}×${_financeH.toInt()})',
    );
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setResizable(false);
      await windowManager.setSize(const Size(_financeW, _financeH));
      await windowManager.setPosition(Offset.zero);
      await windowManager.setBackgroundColor(const Color(0xFF121212));
      await windowManager.setOpacity(1.0);
      await windowManager.setHasShadow(false);
      await windowManager.setSkipTaskbar(false);
      await _resetWindowRegion();
    } catch (e) {
      debugPrint('🔄 [Window] setUnifiedFinanceMode error: $e');
    }
  }

  // ── Legacy methods kept for any remaining references ──────────────────────

  /// Arch mode: 500×80, always-on-top, hidden title bar, positioned at top-center.
  static Future<void> setArchMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint('🔄 [AppMode] Window → arch (500×80, always-on-top)');
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setSize(const Size(500, 80));
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSkipTaskbar(false);
      await centerAtTop();
      await windowManager.setHasShadow(false);
      await _resetWindowRegion();
    } catch (e) {
      debugPrint('🔄 [AppMode] setArchMode error: $e');
    }
  }

  /// Expanded Mode 0: 390×844, no title bar, centered on screen.
  static Future<void> setExpandedMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint('🔄 [AppMode] Window → expanded (390×844)');
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setSize(const Size(390, 844));
      await windowManager.setAlwaysOnTop(false);
      await windowManager.center();
      await windowManager.setHasShadow(false);
      await _resetWindowRegion();
    } catch (e) {
      debugPrint('🔄 [AppMode] setExpandedMode error: $e');
    }
  }

  /// Mode 1: 390×844, normal title bar, centered on screen.
  static Future<void> setMode1() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint('🔄 [AppMode] Window → mode1 (390×844, normal frame)');
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setSize(const Size(390, 844));
      await windowManager.setAlwaysOnTop(false);
      await windowManager.center();
      await windowManager.setHasShadow(false);
      await _resetWindowRegion();
    } catch (e) {
      debugPrint('🔄 [AppMode] setMode1 error: $e');
    }
  }

  /// Wallpaper mode: full-screen, non-topmost, hidden title bar.
  /// Detects the primary display size via screen_retriever.
  static Future<void> setWallpaperMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      final display = await screenRetriever.getPrimaryDisplay();
      final w = display.size.width;
      final h = display.size.height;
      debugPrint('🔄 [AppMode] Window → wallpaper (${w.toInt()}×${h.toInt()})');
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setSize(Size(w, h));
      await windowManager.setPosition(Offset.zero);
      await windowManager.setHasShadow(false);
      await _resetWindowRegion();
    } catch (e) {
      debugPrint('🔄 [AppMode] setWallpaperMode error: $e');
    }
  }

  /// Position the window horizontally centered at y=0 (top of primary display).
  static Future<void> centerAtTop() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      const archWidth = 500.0;
      final display = await windowManager.getBounds();
      final screenWidth = display.width > 800 ? display.width : 1920.0;
      final x = (screenWidth - archWidth) / 2;
      await windowManager.setPosition(Offset(x, 0));
      debugPrint('🔄 [AppMode] Arch positioned at ($x, 0)');
    } catch (e) {
      debugPrint('🔄 [AppMode] centerAtTop error: $e');
    }
  }
}
