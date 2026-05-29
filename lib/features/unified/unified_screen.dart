import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/providers/app_mode_provider.dart';
import 'package:opendur/core/services/computer_control_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/core/utils/window_manager_helper.dart';
import 'package:window_manager/window_manager.dart';
import 'package:opendur/features/unified/widgets/arch_widget.dart';
import 'package:opendur/features/unified/widgets/finance_panel_overlay.dart';
import 'package:opendur/features/unified/widgets/time_date_widget.dart';
import 'package:opendur/features/unified/widgets/unified_search_bar.dart';
import 'package:opendur/features/unified/widgets/slideshow_widget.dart';
import 'package:opendur/features/unified/widgets/weather_widget.dart';

/// Root screen for the unified mode.
///
/// Layout (top → bottom, 280×520 logical pixels):
///   Arch pill  (1.5 in × 0.7 cm, voice + DUR AI)
///   Weather    (compact card, auto-refreshes)
///   Search bar (text → DUR AI)
///   [spacer]
///   Time/Date  (live clock)
///
/// Finance panel slides up from the bottom when a finance voice command is
/// received or the search bar is used. The window expands to 390×844 first
/// so the finance app renders at its design size, then shrinks back on close.
class UnifiedScreen extends ConsumerStatefulWidget {
  const UnifiedScreen({super.key});

  @override
  ConsumerState<UnifiedScreen> createState() => _UnifiedScreenState();
}

class _UnifiedScreenState extends ConsumerState<UnifiedScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _financeCtrl;
  late final Animation<double> _financeAnim;

  StreamSubscription<bool>? _financeSub;

  // Shared chat history for AI commands from arch + search bar
  final List<Map<String, dynamic>> _chatHistory = [];

  @override
  void initState() {
    super.initState();

    _financeCtrl = AnimationController(
      duration: const Duration(milliseconds: 380),
      vsync: this,
    );
    _financeAnim = CurvedAnimation(
      parent: _financeCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    // Fetch system info once after the user is authenticated.
    // Deferred so Firebase has time to restore the session before the
    // request goes out — avoids a guaranteed 403 on first launch.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.listenManual(authStateProvider, (_, next) {
        if (next.valueOrNull != null) {
          ComputerControlService.instance.getSystemInfo().then((_) {
            debugPrint('🖥️ [Unified] System info fetched');
          }).catchError((e) {
            debugPrint('🖥️ [Unified] System info error: $e');
          });
        }
      }, fireImmediately: true);
    });

    // Listen for finance panel open/close voice commands.
    _financeSub = VoiceService.instance.financePanelStream.listen((open) {
      if (open) {
        _openFinance();
      } else {
        final isOpen = ref.read(financePanelProvider);
        if (isOpen) _closeFinance();
      }
    });
  }

  @override
  void dispose() {
    _financeSub?.cancel();
    _financeCtrl.dispose();
    super.dispose();
  }

  // ── Finance panel lifecycle ───────────────────────────────────────────────

  Future<void> _openFinance() async {
    if (ref.read(financePanelProvider)) return; // already open
    // Expand window first so the finance panel has room to render.
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await WindowManagerHelper.setUnifiedFinanceMode();
      // Give Flutter one frame to adjust layout constraints before animating.
      await Future.delayed(const Duration(milliseconds: 60));
    }
    if (!mounted) return;
    ref.read(financePanelProvider.notifier).state = true;
    _financeCtrl.forward(from: 0.0);
  }

  Future<void> _closeFinance() async {
    if (!ref.read(financePanelProvider)) return; // already closed
    await _financeCtrl.reverse();
    if (!mounted) return;
    ref.read(financePanelProvider.notifier).state = false;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await WindowManagerHelper.setUnifiedMode();
    }
  }

  // ── AI command handler (shared between arch + search bar) ─────────────────

  Future<void> _handleCommand(String text) async {
    _chatHistory.add({'role': 'user', 'content': text});
    final result = await ComputerControlService.instance.chat(
      message: text,
      history: List.from(_chatHistory),
    );
    _chatHistory.add({'role': 'assistant', 'content': result.reply});
    await VoiceService.instance.speak(result.reply);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isFinanceOpen = ref.watch(financePanelProvider);
    final isPinned = ref.watch(pinnedProvider);

    // Toggle always-on-top whenever pin state changes.
    ref.listen<bool>(pinnedProvider, (_, pinned) {
      if (defaultTargetPlatform == TargetPlatform.windows) {
        windowManager.setAlwaysOnTop(pinned);
      }
    });

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // ── Rounded, semi-transparent sidebar shell ───────────────────────
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.durDark.withAlpha(102),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                children: [
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 6),
                          ArchWidget(onCommand: _handleCommand),
                          const SizedBox(height: 14),
                          const WeatherWidget(),
                          const SizedBox(height: 14),
                          UnifiedSearchBar(
                            onCommand: _handleCommand,
                            onShowFinances: _openFinance,
                          ),
                          const SizedBox(height: 12),
                          _FinanceButton(onTap: _openFinance),
                          const SizedBox(height: 10),
                          Expanded(
                            child: SlideshowWidget(onOpenFinances: _openFinance),
                          ),
                          const SizedBox(height: 6),
                          const TimeDateWidget(),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),

                  // Pin button — top-right corner
                  Positioned(
                    top: 10,
                    right: 12,
                    child: GestureDetector(
                      onTap: () => ref.read(pinnedProvider.notifier).state = !isPinned,
                      child: Tooltip(
                        message: isPinned ? 'Unpin — allow apps on top' : 'Pin — keep on top',
                        child: Icon(
                          isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                          size: 14,
                          color: isPinned ? AppColors.durGold : AppColors.durTextMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Finance panel — slides up from the bottom ─────────────────────
          if (isFinanceOpen)
            AnimatedBuilder(
              animation: _financeAnim,
              builder: (context, child) {
                final offset = (1.0 - _financeAnim.value) * 844.0;
                return Transform.translate(
                  offset: Offset(0, offset),
                  child: child,
                );
              },
              child: FinancePanelOverlay(onClose: _closeFinance),
            ),
        ],
      ),
    );
  }
}

class _FinanceButton extends StatelessWidget {
  final VoidCallback onTap;
  const _FinanceButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.durGold.withAlpha(20),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppColors.durGold.withAlpha(80)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.account_balance_wallet_rounded,
                color: AppColors.durGold, size: 16),
            SizedBox(width: 8),
            Text(
              'Open Finances',
              style: TextStyle(
                color: AppColors.durGold,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
            SizedBox(width: 6),
            Icon(Icons.keyboard_arrow_up_rounded,
                color: AppColors.durGold, size: 16),
          ],
        ),
      ),
    );
  }
}
