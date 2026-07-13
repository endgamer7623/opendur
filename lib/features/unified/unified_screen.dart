import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/providers/app_mode_provider.dart';
import 'package:opendur/core/services/background_sensor_service.dart';
import 'package:opendur/core/services/computer_control_service.dart';
import 'package:opendur/core/services/mistral_opinion_service.dart';
import 'package:opendur/core/services/mode0_personality_service.dart';
import 'package:opendur/core/services/tier1_confirmation_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/core/utils/window_manager_helper.dart';
import 'package:window_manager/window_manager.dart';
import 'package:opendur/features/unified/widgets/api_status_widget.dart';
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

  // ── Idle system ───────────────────────────────────────────────────────────
  static const _kIdleTimeout = Duration(minutes: 5);
  bool _isIdle = false;
  Timer? _idleTimer;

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
          ComputerControlService.instance
              .getSystemInfo()
              .then((_) {
                debugPrint('🖥️ [Unified] System info fetched');
              })
              .catchError((e) {
                debugPrint('🖥️ [Unified] System info error: $e');
              });
        }
      }, fireImmediately: true);
    });

    BackgroundSensorService.instance.start();
    Mode0PersonalityService.instance.start(); // fire-and-forget async

    _resetIdleTimer(); // start the 5-minute idle countdown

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
    _idleTimer?.cancel();
    _financeSub?.cancel();
    _financeCtrl.dispose();
    Mode0PersonalityService.instance.stop();
    BackgroundSensorService.instance.stop();
    super.dispose();
  }

  // ── Idle helpers ──────────────────────────────────────────────────────────

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    if (_isIdle) {
      // Expand window first, then switch content once the frame at the larger
      // size has been committed — avoids the full column rendering in 160px.
      if (!ref.read(financePanelProvider)) {
        WindowManagerHelper.setUnifiedMode().then((_) {
          if (mounted) setState(() => _isIdle = false);
        });
      } else {
        setState(() => _isIdle = false);
      }
    }
    _idleTimer = Timer(_kIdleTimeout, _enterIdle);
  }

  void _enterIdle() {
    if (!mounted) return;
    // Don't idle while the finance panel is open.
    if (ref.read(financePanelProvider)) {
      _idleTimer = Timer(_kIdleTimeout, _enterIdle);
      return;
    }
    // Switch to empty content - the window manager handles the island display
    setState(() => _isIdle = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Set window to island size at top center with native appearance
        WindowManagerHelper.setIdleMode();
      }
    });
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
    _resetIdleTimer();
    Mode0PersonalityService.instance.notifyInteraction();
    _chatHistory.add({'role': 'user', 'content': text});
    final result = await ComputerControlService.instance.chat(
      message: text,
      history: List.from(_chatHistory),
    );
    _chatHistory.add({'role': 'assistant', 'content': result.reply});

    if (result.actions.isEmpty) {
      // Conversational response (no tool was executed) — speak the LLM reply directly.
      await VoiceService.instance.speak(result.reply);
      return;
    }

    // ── Tier-2: fire HTTP request BEFORE Tier-1 TTS so it runs concurrently ─
    final tier2Future = MistralOpinionService.instance.getOpinion(
      userMessage: text,
      actions: result.actions,
    );

    // ── Tier-1: mood-colored offline confirmation (always speaks) ────────────
    final confirmation = await Tier1ConfirmationService.instance
        .selectConfirmation(actions: result.actions);
    if (confirmation.isNotEmpty) {
      await VoiceService.instance.speak(confirmation);
    } else {
      await VoiceService.instance.speak(result.reply);
    }

    // ── Tier-2: collect result within grace window after T1 finishes ─────────
    // tier2Future already has a kTier2TotalTimeout internal hard cap.
    // We wait at most kPostT1GraceMs more — a miss means silent drop, never
    // a late utterance appearing seconds after the confirmation.
    String? opinion;
    try {
      opinion = await tier2Future.timeout(
        const Duration(milliseconds: kPostT1GraceMs),
        onTimeout: () => null,
      );
    } catch (_) {
      opinion = null;
    }
    if (opinion != null && opinion.isNotEmpty) {
      await VoiceService.instance.speak(opinion);
    }
  }

  // ── Content builders ──────────────────────────────────────────────────────

  /// Full sidebar layout — all widgets, 280×520 window.
  Widget _buildFullContent() {
    return Column(
      key: const ValueKey('full'),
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
        Expanded(child: SlideshowWidget(onOpenFinances: _openFinance)),
        const SizedBox(height: 6),
        const TimeDateWidget(),
        const SizedBox(height: 3),
        const ApiStatusWidget(),
        const SizedBox(height: 3),
      ],
    );
  }

  /// Empty content for idle mode - the window itself is the Dynamic Island.
  Widget _buildIdleContent() {
    // Return an empty container since the window manager handles the display
    return Container(key: const ValueKey('idle'), color: Colors.transparent);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isFinanceOpen = ref.watch(financePanelProvider);
    final isPinned = ref.watch(pinnedProvider);

    return Listener(
      // Only pointer DOWN (click/tap) wakes the app from idle.
      onPointerDown: (_) => _resetIdleTimer(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // ── Rounded sidebar shell — opaque when a bright window is behind ──
            ValueListenableBuilder<bool>(
              valueListenable:
                  BackgroundSensorService.instance.isLightBackground,
              builder: (context, isLight, child) => ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeInOut,
                  width: double.infinity,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.durDark.withAlpha(isLight ? 220 : 102),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: child,
                ),
              ),
              child: Stack(
                children: [
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: _isIdle
                          ? _buildIdleContent()
                          : _buildFullContent(),
                    ),
                  ),
                ],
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
      ),
    ); // closes Listener + Scaffold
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
            Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColors.durGold,
              size: 16,
            ),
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
            Icon(
              Icons.keyboard_arrow_up_rounded,
              color: AppColors.durGold,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}
