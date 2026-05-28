import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

/// Centralises all window_manager calls for mode transitions.
/// All methods are no-ops on non-Windows platforms.
class WindowManagerHelper {
  WindowManagerHelper._();

  // ── Unified sidebar ───────────────────────────────────────────────────────
  // 280×520 logical pixels ≈ 6.1" diagonal at 96 DPI (100% Windows scaling).
  static const _sidebarW = 280.0;
  static const _sidebarH = 520.0;

  // ── Finance panel (expanded) ──────────────────────────────────────────────
  // Matches the existing Mode 1 design size so all finance screens render
  // at the scale they were built for.
  static const _financeW = 390.0;
  static const _financeH = 844.0;

  // Vertical offset from the top of the screen for both sidebar and finance panel.
  static const _topOffset = 180.0;

  /// Unified sidebar: 280×520, always-on-top, no title bar, left edge of screen.
  static Future<void> setUnifiedMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint('🔄 [Window] → unified sidebar (${_sidebarW.toInt()}×${_sidebarH.toInt()})');
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setResizable(false);
      await windowManager.setSize(const Size(_sidebarW, _sidebarH));
      await windowManager.setPosition(const Offset(0, _topOffset));
    } catch (e) {
      debugPrint('🔄 [Window] setUnifiedMode error: $e');
    }
  }

  /// Finance panel expanded: 390×844, always-on-top, no title bar.
  /// Positioned at y=0 (top of screen) so the full panel is always visible
  /// regardless of where the sidebar sits.
  static Future<void> setUnifiedFinanceMode() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint('🔄 [Window] → finance panel (${_financeW.toInt()}×${_financeH.toInt()})');
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setResizable(false);
      await windowManager.setSize(const Size(_financeW, _financeH));
      await windowManager.setPosition(Offset.zero);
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
    } catch (e) {
      debugPrint('🔄 [AppMode] setExpandedMode error: $e');
    }
  }

  /// Mode 1: 390×844, normal title bar, centered on screen.
  static Future<void> setMode1() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    debugPrint('🔄 [AppMode] Window → mode1 (390×844, normal frame)');
    try {
      await windowManager.setTitleBarStyle(TitleBarStyle.normal);
      await windowManager.setSize(const Size(390, 844));
      await windowManager.setAlwaysOnTop(false);
      await windowManager.center();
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
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setSize(Size(w, h));
      await windowManager.setPosition(Offset.zero);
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
