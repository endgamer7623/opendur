import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the finance panel is currently slid up and visible.
final financePanelProvider = StateProvider<bool>((ref) => false);

/// Whether the sidebar is pinned always-on-top.
/// Starts pinned. Tap the pin icon to allow other apps to overlay.
final pinnedProvider = StateProvider<bool>((ref) => true);
