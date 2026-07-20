import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/features/savings/presentation/savings_providers.dart';

// Shared dark palette (matches bills/home/record-income screens).
const _bg = Color(0xFF0B0B0D);
const _accentGreen = Color(0xFF1DB954);
const _surface = Color(0x14FFFFFF);

// Stable per-goal colour palette — same mapping used on the savings stack.
const _goalPalette = <Color>[
  Color(0xFF3B5BDB),
  Color(0xFF0CA678),
  Color(0xFF7048E8),
  Color(0xFFE8590C),
  Color(0xFF1098AD),
  Color(0xFFD6336C),
];

Color _goalColor(SavingsGoalModel goal) =>
    _goalPalette[goal.id.hashCode.abs() % _goalPalette.length];

/// Formats digits with thousands commas as the user types.
class _ThousandsInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = NumberFormat('#,##0', 'en_US').format(int.parse(digits));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// BNPL-style goal detail: a coloured hero card on top, a milestone ladder
/// showing progress toward the target, and a slide-to-confirm "Add funds"
/// bar at the bottom. Opened by tapping a goal tab.
///
/// Unlike a bill (one fixed amount, paid in full), a goal accumulates via
/// variable deposits over time — so the actionable control here is an
/// amount entry + slide, not a single-tap pay.
class GoalDetailScreen extends ConsumerStatefulWidget {
  final String goalId;
  final SavingsGoalModel? initial;

  const GoalDetailScreen({super.key, required this.goalId, this.initial});

  @override
  ConsumerState<GoalDetailScreen> createState() => _GoalDetailScreenState();
}

class _GoalDetailScreenState extends ConsumerState<GoalDetailScreen> {
  final _amountCtrl = TextEditingController();
  bool _saving = false;

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
  bool get _canAdd => _amount > 0;

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(_onChanged);
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    _amountCtrl.removeListener(_onChanged);
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _addFunds(SavingsGoalModel goal) async {
    if (!_canAdd) return;
    setState(() => _saving = true);
    try {
      await ref.read(savingsRepositoryProvider).deposit(goal.id, _amount);
      if (mounted) {
        _amountCtrl.clear();
        setState(() => _saving = false);
      }
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(goalsStreamProvider).valueOrNull;
    final goal = _find(goals, widget.goalId) ?? widget.initial;

    if (goal == null) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(
          child: CircularProgressIndicator(color: Colors.white24),
        ),
      );
    }

    final color = goal.isCompleted ? _accentGreen : _goalColor(goal);

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeroCard(goal: goal, color: color),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 22, 24, 14),
                      child: Text(
                        'Savings milestones',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _MilestonesPanel(goal: goal, color: color),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: goal.isCompleted
                  ? const _GoalReachedBar()
                  : _AddFundsBar(
                      controller: _amountCtrl,
                      currency: goal.currency,
                      canAdd: _canAdd,
                      saving: _saving,
                      onConfirm: () => _addFunds(goal),
                    ),
            ),
            const SizedBox(height: 12),
            _CloseButton(onTap: () => context.pop()),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  static SavingsGoalModel? _find(List<SavingsGoalModel>? goals, String id) {
    if (goals == null) return null;
    for (final g in goals) {
      if (g.id == id) return g;
    }
    return null;
  }
}

// ── Formatting helpers ───────────────────────────────────────────────────────

String _money(double v, String currency) =>
    '${NumberFormat('#,##0', 'en_US').format(v)} $currency';

String _upperDate(DateTime d) {
  const months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

Color _shade(Color c, double amount) =>
    Color.alphaBlend(Colors.black.withValues(alpha: amount), c);

// ── Hero card ─────────────────────────────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  final SavingsGoalModel goal;
  final Color color;

  const _HeroCard({required this.goal, required this.color});

  @override
  Widget build(BuildContext context) {
    const on = Colors.white;
    final muted = on.withValues(alpha: 0.72);
    final remaining = goal.remaining;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, _shade(color, 0.14)],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
                ),
                alignment: Alignment.center,
                child: Text(goal.emoji, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: on,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      goal.deadline != null
                          ? 'BY ${_upperDate(goal.deadline!)}'
                          : 'NO DEADLINE',
                      style: TextStyle(
                        color: muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _money(goal.targetAmount, goal.currency),
                    style: TextStyle(
                      color: on,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    goal.isCompleted
                        ? 'Goal reached'
                        : '${_money(remaining, goal.currency)} left',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          Divider(color: on.withValues(alpha: 0.18), height: 1),
          const SizedBox(height: 16),
          Row(
            children: [
              _MetaColumn(
                label: 'Saved so far',
                value: _money(goal.currentAmount, goal.currency),
                on: on,
                muted: muted,
                align: CrossAxisAlignment.start,
              ),
              const Spacer(),
              _MetaColumn(
                label: 'Status',
                value: goal.isCompleted
                    ? '🎉 Complete'
                    : (goal.isOnTrack ? 'On track' : 'Behind'),
                on: on,
                muted: muted,
                align: CrossAxisAlignment.end,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color on;
  final Color muted;
  final CrossAxisAlignment align;

  const _MetaColumn({
    required this.label,
    required this.value,
    required this.on,
    required this.muted,
    required this.align,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(color: on, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

// ── Frosted milestones panel ─────────────────────────────────────────────────

class _MilestonesPanel extends StatelessWidget {
  final SavingsGoalModel goal;
  final Color color;

  const _MilestonesPanel({required this.goal, required this.color});

  static const _steps = [0.25, 0.50, 0.75, 1.0];

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x14FFFFFF), Color(0x0AFFFFFF)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Stack(
          children: [
            Positioned(
              left: -30,
              bottom: -50,
              child: _Glow(size: 190, color: color.withValues(alpha: 0.2)),
            ),
            const Positioned(
              right: -20,
              bottom: -40,
              child: _Glow(size: 150, color: Color(0x33D9E85F)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _steps.length; i++) ...[
                    _MilestoneRow(
                      pct: _steps[i],
                      amount: goal.targetAmount * _steps[i],
                      currency: goal.currency,
                      reached: goal.currentAmount >= goal.targetAmount * _steps[i],
                      color: color,
                    ),
                    if (i != _steps.length - 1)
                      Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MilestoneRow extends StatelessWidget {
  final double pct;
  final double amount;
  final String currency;
  final bool reached;
  final Color color;

  const _MilestoneRow({
    required this.pct,
    required this.amount,
    required this.currency,
    required this.reached,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Colors.white.withValues(alpha: reached ? 0.92 : 0.5);
    final secondary = Colors.white.withValues(alpha: reached ? 0.62 : 0.4);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              '${(pct * 100).round()}%',
              style: TextStyle(color: secondary, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              pct == 1.0 ? 'Full target' : 'Milestone',
              style: TextStyle(
                color: primary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
          Text(
            _money(amount, currency),
            style: TextStyle(color: primary, fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 16),
          if (reached)
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
            )
          else
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.6),
              ),
            ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;
  const _Glow({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

// ── Add funds: amount entry + quick presets ───────────────────────────────────

class _AddFundsBar extends StatelessWidget {
  final TextEditingController controller;
  final String currency;
  final bool canAdd;
  final bool saving;
  final VoidCallback onConfirm;

  const _AddFundsBar({
    required this.controller,
    required this.currency,
    required this.canAdd,
    required this.saving,
    required this.onConfirm,
  });

  static const _presets = [10000.0, 50000.0, 100000.0];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFBFBFBF)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$currency ',
                style: const TextStyle(color: Colors.black54, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: [_ThousandsInputFormatter()],
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                  cursorColor: _accentGreen,
                  decoration: const InputDecoration(
                    hintText: '0',
                    hintStyle: TextStyle(color: Colors.black26, fontSize: 28, fontWeight: FontWeight.w800),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final p in _presets) ...[
              Expanded(
                child: _PresetChip(
                  label: NumberFormat.compact().format(p),
                  onTap: () => controller.text =
                      NumberFormat('#,##0', 'en_US').format(p),
                ),
              ),
              if (p != _presets.last) const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _SlideToAddButton(enabled: canAdd, saving: saving, onConfirm: onConfirm),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _PresetChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Text(
          '+$label',
          style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

// ── Slide-to-add-funds bar ───────────────────────────────────────────────────

class _SlideToAddButton extends StatefulWidget {
  final bool enabled;
  final bool saving;
  final VoidCallback onConfirm;

  const _SlideToAddButton({
    required this.enabled,
    required this.saving,
    required this.onConfirm,
  });

  @override
  State<_SlideToAddButton> createState() => _SlideToAddButtonState();
}

class _SlideToAddButtonState extends State<_SlideToAddButton>
    with SingleTickerProviderStateMixin {
  static const _thumbSize = 46.0;
  static const _trackHeight = 58.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  bool _dragging = false;
  bool _confirmed = false;

  @override
  void didUpdateWidget(covariant _SlideToAddButton old) {
    super.didUpdateWidget(old);
    if ((!widget.enabled && old.enabled) || (!widget.saving && old.saving)) {
      _confirmed = false;
      _controller.animateTo(0, curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details, double maxDx) {
    if (!widget.enabled || widget.saving || _confirmed || maxDx <= 0) return;
    final next = (_controller.value * maxDx + details.delta.dx) / maxDx;
    _controller.value = next.clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled || widget.saving || _confirmed) return;
    setState(() => _dragging = false);
    if (_controller.value > 0.82) {
      _confirmed = true;
      _controller.animateTo(1.0, curve: Curves.easeOut).whenComplete(() {
        widget.onConfirm();
      });
    } else {
      _controller.animateTo(0, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && !widget.saving;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDx = math.max(0.0, constraints.maxWidth - _thumbSize - 12);
        return Container(
          width: double.infinity,
          height: _trackHeight,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: widget.enabled ? 0.14 : 0.06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.enabled
                  ? _accentGreen.withValues(alpha: 0.6)
                  : Colors.white.withValues(alpha: 0.10),
              width: widget.enabled ? 1.4 : 1,
            ),
            boxShadow: widget.enabled
                ? [
                    BoxShadow(
                      color: _accentGreen.withValues(alpha: 0.22),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final dx = widget.saving ? maxDx : _controller.value * maxDx;
                final trailWidth = dx + _thumbSize / 2 + 7;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: trailWidth,
                      child: Container(color: _accentGreen.withValues(alpha: 0.32)),
                    ),
                    Text(
                      widget.saving
                          ? 'Adding…'
                          : (widget.enabled ? 'Slide to add funds' : 'Enter an amount'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: active || widget.saving ? 1 : 0.45),
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Positioned(
                      left: 7 + dx,
                      child: GestureDetector(
                        onHorizontalDragStart:
                            active ? (_) => setState(() => _dragging = true) : null,
                        onHorizontalDragUpdate:
                            active ? (d) => _onDragUpdate(d, maxDx) : null,
                        onHorizontalDragEnd: active ? _onDragEnd : null,
                        child: Container(
                          width: _thumbSize,
                          height: _thumbSize,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: widget.enabled ? 1 : 0.5),
                            shape: BoxShape.circle,
                            boxShadow: _dragging
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.3),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: widget.saving
                              ? const Padding(
                                  padding: EdgeInsets.all(13),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: _accentGreen,
                                  ),
                                )
                              : const Icon(
                                  Icons.keyboard_double_arrow_right_rounded,
                                  color: _accentGreen,
                                  size: 22,
                                ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

// ── Goal-reached static bar ───────────────────────────────────────────────────

class _GoalReachedBar extends StatelessWidget {
  const _GoalReachedBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _accentGreen.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _accentGreen.withValues(alpha: 0.4)),
      ),
      child: const Text(
        '🎉  Goal reached',
        style: TextStyle(color: _accentGreen, fontSize: 15.5, fontWeight: FontWeight.w800),
      ),
    );
  }
}

// ── Close button ─────────────────────────────────────────────────────────────

class _CloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: const BoxDecoration(color: Color(0xFF1B1B1E), shape: BoxShape.circle),
        child: const Icon(Icons.close_rounded, color: Colors.white70, size: 24),
      ),
    );
  }
}
