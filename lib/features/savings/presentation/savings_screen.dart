import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_screen.dart'
    show showNavMenu;
import 'package:opendur/features/savings/data/savings_repository.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/shared/widgets/confirm_dialog.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';

// ── BNPL-style dark palette (shared look with the Bills screen) ──────────────
const _bg = Color(0xFF0B0B0D);
const _accentGreen = Color(0xFF1DB954);

final _goalsStreamProvider = StreamProvider<List<SavingsGoalModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value(mockSavingsGoals);
  return SavingsRepository().watchAll();
});

final _savingsRepoProvider = Provider((_) => SavingsRepository());

class SavingsScreen extends ConsumerStatefulWidget {
  const SavingsScreen({super.key});

  @override
  ConsumerState<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends ConsumerState<SavingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight =
        await ref.read(proactiveServiceProvider).getInsight('savings');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  Widget build(BuildContext context) {
    final goalsAsync = ref.watch(_goalsStreamProvider);
    final user = ref.watch(userProfileProvider).valueOrNull;
    final goals = goalsAsync.valueOrNull ?? const <SavingsGoalModel>[];

    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Fixed top section — header + summary card (top ~60% of the screen).
          Expanded(
            flex: 60,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  displayName: user?.displayName ?? 'there',
                  photoUrl: user?.photoUrl,
                  onAdd: () => context.push(AppRoutes.addGoal),
                ),
                _SavingsSummaryCard(goals: goals),
              ],
            ),
          ),
          // Goals container — sits at ~60%, scrolls internally.
          Expanded(
            flex: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text(
                    'Your goals',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Expanded(
                  child: goalsAsync.when(
                    loading: () => const ShimmerList(),
                    error: (e, _) => ErrorState(
                      message: e.toString(),
                      onRetry: () => ref.invalidate(_goalsStreamProvider),
                    ),
                    data: (goals) {
                      if (goals.isEmpty) {
                        return _EmptyGoals(
                          onAction: () => context.push(AppRoutes.addGoal),
                        );
                      }
                      // Active goals first (by priority order from the repo),
                      // completed ones tucked to the bottom of the deck.
                      final active =
                          goals.where((g) => !g.isCompleted).toList();
                      final done = goals.where((g) => g.isCompleted).toList();
                      return _StackingGoals(goals: [...active, ...done]);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header (avatar + greeting + menu) ─────────────────────────────────────────

class _Header extends StatelessWidget {
  final String displayName;
  final String? photoUrl;
  final VoidCallback onAdd;

  const _Header({
    required this.displayName,
    required this.photoUrl,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final firstName = displayName.split(' ').first;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Avatar(photoUrl: photoUrl, displayName: displayName),
                const Spacer(),
                _GridMenuButton(onTap: () => showNavMenu(context)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Hi, $firstName!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text('🐖', style: TextStyle(fontSize: 22)),
                const Spacer(),
                GestureDetector(
                  onTap: onAdd,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: _accentGreen,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Four-sector grid button that opens the nav popup (same as the home screen).
class _GridMenuButton extends StatelessWidget {
  final VoidCallback onTap;

  const _GridMenuButton({required this.onTap});

  Widget _tile() => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(2.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B1E),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [_tile(), const SizedBox(width: 3), _tile()],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [_tile(), const SizedBox(width: 3), _tile()],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? photoUrl;
  final String displayName;

  const _Avatar({required this.photoUrl, required this.displayName});

  @override
  Widget build(BuildContext context) {
    if (photoUrl != null && photoUrl!.isNotEmpty) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: photoUrl!,
          width: 46,
          height: 46,
          fit: BoxFit.cover,
          placeholder: (_, _) => _fallback(),
          errorWidget: (_, _, _) => _fallback(),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    final letter = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'O';
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFF2A2A2E),
        shape: BoxShape.circle,
      ),
      child: Text(
        letter,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ── Savings summary card ──────────────────────────────────────────────────────

class _SavingsSummaryCard extends StatelessWidget {
  final List<SavingsGoalModel> goals;

  const _SavingsSummaryCard({required this.goals});

  @override
  Widget build(BuildContext context) {
    final totalCurrent = goals.fold<double>(0, (s, g) => s + g.currentAmount);
    final totalTarget = goals.fold<double>(0, (s, g) => s + g.targetAmount);
    final overallPct = totalTarget > 0 ? totalCurrent / totalTarget : 0.0;
    final reached = goals.where((g) => g.isCompleted).length;
    final currency = goals.isNotEmpty ? goals.first.currency : 'UGX';

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        // Frosted translucent sage gradient — same treatment as the Bills card.
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x597C8270),
            Color.fromARGB(89, 94, 98, 82),
            Color(0x59868C76),
          ],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // Lime highlight glow.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.5, 0.05),
                    radius: 0.9,
                    colors: [Color(0x6BB6E85F), Color(0x00000000)],
                  ),
                ),
              ),
            ),
            // Abstract soft blobs.
            const Positioned(
              left: -46,
              bottom: -34,
              child: _Blob(size: 190, color: Color(0x448FE388)),
            ),
            const Positioned(
              right: -34,
              top: -26,
              child: _Blob(size: 160, color: Color(0x2AFFFFFF)),
            ),
            // Contour texture.
            Positioned.fill(child: CustomPaint(painter: _CardContourPainter())),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Total saved',
                        style: AppTextStyles.labelMedium.copyWith(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Color(0x1AFFFFFF),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.savings_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    CurrencyFormatter.compact(totalCurrent, currency: currency),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        'of ${CurrencyFormatter.compact(totalTarget, currency: currency)} target',
                        style: AppTextStyles.labelSmall
                            .copyWith(color: Colors.white54),
                      ),
                      const SizedBox(width: 6),
                      const Text('🎯', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: overallPct.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: const Color(0x22FFFFFF),
                      color: _accentGreen,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$reached of ${goals.length} goals reached',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: Colors.white38,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Frosted-card helpers (shared look with the Bills screen) ─────────────────

class _Blob extends StatelessWidget {
  final double size;
  final Color color;

  const _Blob({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _CardContourPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = Colors.white.withValues(alpha: 0.06);

    final center = Offset(size.width * 0.72, size.height * 0.4);
    for (var i = 1; i <= 8; i++) {
      final r = i * 26.0;
      canvas.drawOval(
        Rect.fromCenter(center: center, width: r * 1.7, height: r * 1.15),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Empty state (dark) ────────────────────────────────────────────────────────

class _EmptyGoals extends StatelessWidget {
  final VoidCallback onAction;

  const _EmptyGoals({required this.onAction});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🏦', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 20),
            const Text(
              'No savings goals',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Set up goals like an emergency fund, a new laptop, or a holiday trip.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: Colors.white54),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: _accentGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('Add Goal'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sticky-stacking goals container ──────────────────────────────────────────

/// Scroll-driven stack: at rest the tabs overlap by [_expandedStep]. As you
/// scroll, each tab locks into the top pile at an [_peek] sliver while the ones
/// still descending keep their spacing until they lock — so the deck stays
/// connected top-to-bottom (identical behaviour to the Bills stack).
class _StackingGoals extends StatefulWidget {
  final List<SavingsGoalModel> goals;

  const _StackingGoals({required this.goals});

  @override
  State<_StackingGoals> createState() => _StackingGoalsState();
}

class _StackingGoalsState extends State<_StackingGoals> {
  // Tab height.
  static const _cardHeight = 97.0;
  // Spacing between tab tops at rest.
  static const _expandedStep = 68.0;
  // Collapsed sliver shown for each tab once it locks into the top pile.
  static const _peek = 20.0;

  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final goals = widget.goals;
    final n = goals.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportH = constraints.maxHeight;
        final bottomPin = math.max(0.0, viewportH - _cardHeight);
        // Scroll just far enough to bring the last tab to the bottom of the
        // viewport. Because tab spacing only ever shrinks (68 → 20) and never
        // exceeds the tab height (97), consecutive tabs always overlap — no
        // gaps, no bg reveal.
        final maxOffset =
            n >= 2 ? math.max(0.0, (n - 1) * _expandedStep - bottomPin) : 0.0;

        return SingleChildScrollView(
          controller: _controller,
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: viewportH + maxOffset,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final offset = _controller.hasClients
                      ? _controller.offset.clamp(0.0, maxOffset)
                      : 0.0;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = 0; i < n; i++)
                        Positioned(
                          // Every tab descends with the scroll, then locks into
                          // the top pile at an [_peek] sliver. The last tab
                          // lands at the bottom because [maxOffset] caps the
                          // scroll there.
                          top: math.max(
                            i * _expandedStep,
                            i * _peek + offset,
                          ),
                          left: 0,
                          right: 0,
                          height: _cardHeight,
                          child: _GoalCardWrapper(
                            goal: goals[i],
                            height: _cardHeight,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Goal card wrapper (handles actions via provider) ─────────────────────────

class _GoalCardWrapper extends ConsumerWidget {
  final SavingsGoalModel goal;
  final double height;

  const _GoalCardWrapper({required this.goal, required this.height});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GoalCard(
      goal: goal,
      height: height,
      // Tap → add funds; long-press → actions (edit / delete).
      onTap: () => _showAddFundsDialog(context, ref, goal),
      onLongPress: () => _showActions(context, ref),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1B1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 8),
              if (!goal.isCompleted)
                ListTile(
                  leading: const Icon(Icons.add_rounded, color: Colors.white),
                  title: const Text('Add funds',
                      style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showAddFundsDialog(context, ref, goal);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: Colors.white),
                title:
                    const Text('Edit', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.addGoal, extra: goal);
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Color(0xFFEF5350)),
                title: const Text(
                  'Delete',
                  style: TextStyle(color: Color(0xFFEF5350)),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final confirmed = await showConfirmDialog(
                    context: context,
                    title: 'Delete "${goal.name}"?',
                    message: 'This will remove the goal and its progress.',
                  );
                  if (confirmed == true) {
                    await ref.read(_savingsRepoProvider).delete(goal.id);
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _showAddFundsDialog(
      BuildContext context, WidgetRef ref, SavingsGoalModel goal) {
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1B1B1E),
        title: Text('Add to ${goal.name}',
            style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Amount (${goal.currency})',
            labelStyle: const TextStyle(color: Colors.white54),
            prefixIcon: const Icon(Icons.savings_outlined, color: Colors.white54),
            enabledBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: Colors.white24),
            ),
            focusedBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: _accentGreen),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _accentGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final amount = double.tryParse(ctrl.text.replaceAll(',', ''));
              if (amount != null && amount > 0) {
                ref.read(_savingsRepoProvider).deposit(goal.id, amount);
                Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

// ── Goal tab card (mirrors BillCard) ─────────────────────────────────────────

/// A single coloured goal card in the overlapping savings stack.
class GoalCard extends StatelessWidget {
  final SavingsGoalModel goal;
  final double height;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const GoalCard({
    super.key,
    required this.goal,
    required this.height,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    // Dark overlay on every tab: darken the goal colour but stay opaque.
    final base = goal.isCompleted ? _accentGreen : _goalColor(goal);
    final cardColor = Color.alphaBlend(
      Colors.black.withValues(alpha: 0.4),
      base,
    );
    const on = Colors.white;
    final done = goal.isCompleted;
    final pct = goal.progressPct;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        decoration: BoxDecoration(
          color: cardColor,
          // Rounded top, square bottom — the tabs tuck under each other.
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 18,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _EmojiBadge(emoji: goal.emoji),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    goal.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: on,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: on.withValues(alpha: 0.7),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.compact(
                    goal.currentAmount,
                    currency: goal.currency,
                  ),
                  style: const TextStyle(
                    color: on,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                _ProgressDots(
                  filled: done ? 4 : (pct * 4).round().clamp(0, 4),
                  onColor: on,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String get _subtitle {
    if (goal.isCompleted) return 'Completed';
    if (goal.deadline != null) return AppDateUtils.shortDate(goal.deadline!);
    return '${(goal.progressPct * 100).round()}% saved';
  }
}

class _EmojiBadge extends StatelessWidget {
  final String emoji;

  const _EmojiBadge({required this.emoji});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      alignment: Alignment.center,
      child: Text(emoji, style: const TextStyle(fontSize: 22)),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  final int filled;
  final Color onColor;

  const _ProgressDots({required this.filled, required this.onColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 4; i++) ...[
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: onColor.withValues(alpha: i < filled ? 0.95 : 0.32),
              shape: BoxShape.circle,
            ),
          ),
          if (i != 3) const SizedBox(width: 3),
        ],
      ],
    );
  }
}

// Stable per-goal colour palette (used when the goal isn't completed).
const _goalPalette = <Color>[
  Color(0xFF3B5BDB), // indigo
  Color(0xFF0CA678), // teal
  Color(0xFF7048E8), // violet
  Color(0xFFE8590C), // orange
  Color(0xFF1098AD), // cyan
  Color(0xFFD6336C), // pink
];

Color _goalColor(SavingsGoalModel goal) =>
    _goalPalette[goal.id.hashCode.abs() % _goalPalette.length];
