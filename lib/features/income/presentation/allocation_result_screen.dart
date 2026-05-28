import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/income/data/allocation_lock_repository.dart';
import 'package:opendur/features/income/domain/allocation_result_model.dart';

class AllocationResultScreen extends StatefulWidget {
  final AllocationResultModel result;
  final String currency;

  const AllocationResultScreen({
    super.key,
    required this.result,
    required this.currency,
  });

  @override
  State<AllocationResultScreen> createState() => _AllocationResultScreenState();
}

class _AllocationResultScreenState extends State<AllocationResultScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  final _lockRepo = AllocationLockRepository();
  bool _isLocked = false;
  DateTime? _lockUntil;

  Future<void> _showLockSheet() async {
    final allocId = widget.result.allocationId;
    if (allocId.isEmpty) return;

    final days = await showModalBottomSheet<int>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text('Lock this allocation', style: AppTextStyles.labelLarge),
            const SizedBox(height: 4),
            Text(
              'Prevent changes for a set period — builds discipline.',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.lightTextSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            for (final d in [7, 14, 30])
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text('$d days'),
                onTap: () => Navigator.pop(context, d),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (days == null || !mounted) return;

    try {
      final res = await _lockRepo.lockAllocation(allocId, days);
      final until = DateTime.tryParse(res['lock_until'] as String? ?? '');
      if (mounted) {
        setState(() {
          _isLocked = true;
          _lockUntil = until;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['message'] as String? ?? 'Locked for $days days.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not lock allocation: $e')),
        );
      }
    }
  }

  Future<void> _requestUnlock() async {
    final allocId = widget.result.allocationId;
    if (allocId.isEmpty) return;
    try {
      final res = await _lockRepo.requestUnlock(allocId);
      final msg = res['friction_message'] as String? ?? '';
      final allowed = res['allowed'] as bool? ?? false;
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(allowed ? 'Override allowed (once)' : 'Override refused'),
          content: Text(msg),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
            if (allowed)
              TextButton(
                onPressed: () {
                  setState(() => _isLocked = false);
                  Navigator.pop(context);
                },
                child: const Text('Proceed anyway'),
              ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  late final Animation<double> _arcProgress;
  late final Animation<double> _totalCount;
  late final Animation<double> _billsSlide;
  late final Animation<double> _savingsSlide;
  late final Animation<double> _investSlide;
  late final Animation<double> _billsCount;
  late final Animation<double> _savingsCount;
  late final Animation<double> _investCount;
  late final Animation<double> _footerFade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    final r = widget.result;

    _arcProgress = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );

    _totalCount = Tween<double>(begin: 0, end: r.totalIncome).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
      ),
    );

    _billsSlide = Tween<double>(begin: 48, end: 0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.18, 0.46, curve: Curves.easeOut),
      ),
    );
    _savingsSlide = Tween<double>(begin: 48, end: 0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.30, 0.58, curve: Curves.easeOut),
      ),
    );
    _investSlide = Tween<double>(begin: 48, end: 0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.42, 0.70, curve: Curves.easeOut),
      ),
    );

    _billsCount = Tween<double>(begin: 0, end: r.billsAllocated).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.22, 0.65, curve: Curves.easeOut),
      ),
    );
    _savingsCount = Tween<double>(begin: 0, end: r.savingsAllocated).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.34, 0.77, curve: Curves.easeOut),
      ),
    );
    _investCount =
        Tween<double>(begin: 0, end: r.investmentsAllocated).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.46, 0.89, curve: Curves.easeOut),
      ),
    );

    _footerFade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.75, 1.0, curve: Curves.easeIn),
    );

    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ──────────────────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                        child: Text('Income Split',
                            style: AppTextStyles.displaySmall)),
                    _StatusBadge(status: r.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Here\'s how your money was split',
                  style: AppTextStyles.bodyMedium
                      .copyWith(color: AppColors.lightTextSecondary),
                ),

                // ── Dur reasoning card (full LLM explanation) ────────────────
                if (r.reasoning.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardGradientStart.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.cardGradientStart.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor:
                              AppColors.cardGradientStart.withValues(alpha: 0.18),
                          child: Text(
                            'D',
                            style: AppTextStyles.labelSmall.copyWith(
                              color: AppColors.cardGradientStart,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            r.reasoning,
                            style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.lightTextSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (r.aiMessage.isNotEmpty) ...[
                  // Fallback: show short ai_message if no full reasoning
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.cardGradientStart.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.cardGradientStart.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('🤖', style: TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            r.aiMessage,
                            style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.lightTextSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 28),

                // ── Split ring + total ───────────────────────────────────────
                Center(
                  child: Column(
                    children: [
                      _SplitRing(
                        progress: _arcProgress.value,
                        billsPct: r.billsPct,
                        savingsPct: r.savingsPct,
                        investsPct: r.investmentsPct,
                      ),
                      const SizedBox(height: 16),
                      Text('Total Income', style: AppTextStyles.labelMedium),
                      const SizedBox(height: 2),
                      Text(
                        CurrencyFormatter.format(_totalCount.value,
                            currency: widget.currency),
                        style: AppTextStyles.amountLarge,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                // ── Bills Vault ──────────────────────────────────────────────
                _AnimatedBoxCard(
                  slide: _billsSlide.value,
                  emoji: '🧾',
                  label: 'Bills Vault',
                  amount: _billsCount.value,
                  currency: widget.currency,
                  color: AppColors.billsColor,
                  barValue: r.totalIncome > 0
                      ? (_billsCount.value / r.totalIncome).clamp(0.0, 1.0)
                      : 0.0,
                  pct: r.billsPct,
                  subtitle: r.billsAllocations.isEmpty
                      ? null
                      : '${r.billsAllocations.length} bill${r.billsAllocations.length == 1 ? '' : 's'} updated',
                  children: r.billsAllocations
                      .map((b) => _BillProgressRow(
                            name: b.billName,
                            progressPct: b.progressPct,
                            newTotal: b.newTotal,
                            billAmount: b.billAmount,
                            isFullyFunded: b.isFullyFunded,
                            currency: widget.currency,
                            reason: b.reason,
                          ))
                      .toList(),
                ),

                const SizedBox(height: 12),

                // ── Savings Core ─────────────────────────────────────────────
                _AnimatedBoxCard(
                  slide: _savingsSlide.value,
                  emoji: '🏦',
                  label: 'Savings Core',
                  amount: _savingsCount.value,
                  currency: widget.currency,
                  color: AppColors.savingsColor,
                  barValue: r.totalIncome > 0
                      ? (_savingsCount.value / r.totalIncome).clamp(0.0, 1.0)
                      : 0.0,
                  pct: r.savingsPct,
                  subtitle: r.savingsAllocations.isEmpty
                      ? null
                      : '${r.savingsAllocations.length} container${r.savingsAllocations.length == 1 ? '' : 's'} funded',
                  children: r.savingsAllocations
                      .map((s) => _SavingsProgressRow(
                            name: s.containerName,
                            progressPct: s.progressPct,
                            newTotal: s.newTotal,
                            target: s.target,
                            currency: widget.currency,
                            reason: s.reason,
                          ))
                      .toList(),
                ),

                const SizedBox(height: 12),

                // ── Investment Wallet ────────────────────────────────────────
                _AnimatedBoxCard(
                  slide: _investSlide.value,
                  emoji: '📈',
                  label: 'Investment Wallet',
                  amount: _investCount.value,
                  currency: widget.currency,
                  color: AppColors.investmentsColor,
                  barValue: r.totalIncome > 0
                      ? (_investCount.value / r.totalIncome).clamp(0.0, 1.0)
                      : 0.0,
                  pct: r.investmentsPct,
                  subtitle: r.investmentSuggestions.isEmpty
                      ? null
                      : '${r.investmentSuggestions.length} suggestion${r.investmentSuggestions.length == 1 ? '' : 's'}',
                  children: r.investmentSuggestions
                      .map((i) => _InvestmentSuggestionRow(
                            name: i.assetName,
                            action: i.action,
                            amountSuggested: i.amountSuggested,
                            currency: widget.currency,
                            userActionRequired: i.userActionRequired,
                          ))
                      .toList(),
                ),

                // ── Reserve buffer (if set aside this cycle) ─────────────────
                if (r.reserveAdded > 0) ...[
                  const SizedBox(height: 12),
                  Transform.translate(
                    offset: Offset(0, _investSlide.value),
                    child: Opacity(
                      opacity: (1 - (_investSlide.value / 48)).clamp(0.0, 1.0),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color:
                              AppColors.lightTextSecondary.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppColors.lightTextSecondary
                                  .withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            const Text('🔒',
                                style: TextStyle(fontSize: 20)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Reserve Buffer',
                                      style: AppTextStyles.labelLarge),
                                  Text(
                                    'Set aside for future bills — total reserve: '
                                    '${CurrencyFormatter.compact(r.newReserveTotal, currency: widget.currency)}',
                                    style: AppTextStyles.labelSmall.copyWith(
                                        color: AppColors.lightTextSecondary),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '+${CurrencyFormatter.compact(r.reserveAdded, currency: widget.currency)}',
                              style: AppTextStyles.amountSmall.copyWith(
                                  color: AppColors.lightTextSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                // ── Unallocated (if any) ─────────────────────────────────────
                if (r.unallocated > 0) ...[
                  const SizedBox(height: 12),
                  _AnimatedBoxCard(
                    slide: _investSlide.value,
                    emoji: '💼',
                    label: 'Unallocated',
                    amount: r.unallocated,
                    currency: widget.currency,
                    color: AppColors.lightTextSecondary,
                    barValue: (r.unallocatedPct / 100).clamp(0.0, 1.0),
                    pct: r.unallocatedPct,
                  ),
                ],

                // ── Warnings ─────────────────────────────────────────────────
                if (r.warnings.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  FadeTransition(
                    opacity: _footerFade,
                    child: Column(
                      children:
                          r.warnings.map((w) => _WarningTile(message: w)).toList(),
                    ),
                  ),
                ],

                const SizedBox(height: 32),

                // ── Lock allocation ───────────────────────────────────────────
                if (widget.result.allocationId.isNotEmpty)
                  FadeTransition(
                    opacity: _footerFade,
                    child: _isLocked
                        ? Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: AppColors.cardGradientStart.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.cardGradientStart.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.lock, size: 16, color: AppColors.cardGradientStart),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _lockUntil != null
                                        ? 'Locked until ${_lockUntil!.day}/${_lockUntil!.month}/${_lockUntil!.year}'
                                        : 'Allocation locked',
                                    style: AppTextStyles.labelSmall.copyWith(color: AppColors.cardGradientStart),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _requestUnlock,
                                  child: const Text('Override'),
                                ),
                              ],
                            ),
                          )
                        : SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.lock_outline, size: 16),
                              label: const Text('Lock this allocation'),
                              onPressed: _showLockSheet,
                            ),
                          ),
                  ),

                // ── Done ─────────────────────────────────────────────────────
                FadeTransition(
                  opacity: _footerFade,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                  ),
                ),

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Split ring ────────────────────────────────────────────────────────────────

class _SplitRing extends StatelessWidget {
  final double progress;
  final double billsPct;
  final double savingsPct;
  final double investsPct;

  const _SplitRing({
    required this.progress,
    required this.billsPct,
    required this.savingsPct,
    required this.investsPct,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: 100,
          height: 100,
          child: CustomPaint(
            painter: _ArcPainter(
              progress: progress,
              billsPct: billsPct,
              savingsPct: savingsPct,
              investsPct: investsPct,
            ),
          ),
        ),
        Icon(
          Icons.account_balance_wallet_outlined,
          color: progress > 0.85 ? AppColors.cardGradientStart : AppColors.lightTextMuted,
          size: 30,
        ),
      ],
    );
  }
}

class _ArcPainter extends CustomPainter {
  final double progress;
  final double billsPct;
  final double savingsPct;
  final double investsPct;

  const _ArcPainter({
    required this.progress,
    required this.billsPct,
    required this.savingsPct,
    required this.investsPct,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    const gapDeg = 5.0;
    final gapRad = gapDeg * math.pi / 180;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.lightSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10,
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;

    final segments = [
      (AppColors.billsColor, billsPct),
      (AppColors.savingsColor, savingsPct),
      (AppColors.investmentsColor, investsPct),
    ];

    var startAngle = -math.pi / 2;
    for (final (color, pct) in segments) {
      if (pct <= 0) {
        startAngle += (pct / 100) * 2 * math.pi;
        continue;
      }
      final fullSweep = (pct / 100) * 2 * math.pi - gapRad;
      final sweep = fullSweep * progress;
      if (sweep > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          startAngle + gapRad / 2,
          sweep,
          false,
          paint..color = color,
        );
      }
      startAngle += (pct / 100) * 2 * math.pi;
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.progress != progress ||
      old.billsPct != billsPct ||
      old.savingsPct != savingsPct ||
      old.investsPct != investsPct;
}

// ── Animated box card ─────────────────────────────────────────────────────────

class _AnimatedBoxCard extends StatelessWidget {
  final double slide;
  final String emoji;
  final String label;
  final double amount;
  final String currency;
  final Color color;
  final double barValue;
  final double pct;
  final String? subtitle;
  final List<Widget> children;

  const _AnimatedBoxCard({
    required this.slide,
    required this.emoji,
    required this.label,
    required this.amount,
    required this.currency,
    required this.color,
    required this.barValue,
    required this.pct,
    this.subtitle,
    this.children = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: Offset(0, slide),
      child: Opacity(
        opacity: (1 - (slide / 48)).clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: AppTextStyles.labelLarge),
                          if (subtitle != null) ...[
                            const SizedBox(height: 1),
                            Text(subtitle!,
                                style: AppTextStyles.labelSmall
                                    .copyWith(color: color)),
                          ],
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: barValue,
                              backgroundColor: color.withValues(alpha: 0.15),
                              valueColor: AlwaysStoppedAnimation(color),
                              minHeight: 4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          CurrencyFormatter.compact(amount,
                              currency: currency),
                          style: AppTextStyles.amountColored(color),
                        ),
                        Text(
                          '${pct.round()}%',
                          style:
                              AppTextStyles.labelSmall.copyWith(color: color),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (children.isNotEmpty) ...[
                Divider(height: 1, color: color.withValues(alpha: 0.2)),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(children: children),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Detail row widgets ────────────────────────────────────────────────────────

class _BillProgressRow extends StatelessWidget {
  final String name;
  final double progressPct;
  final double newTotal;
  final double billAmount;
  final bool isFullyFunded;
  final String currency;
  final String reason;

  const _BillProgressRow({
    required this.name,
    required this.progressPct,
    required this.newTotal,
    required this.billAmount,
    required this.isFullyFunded,
    required this.currency,
    this.reason = '',
  });

  @override
  Widget build(BuildContext context) {
    final barColor =
        isFullyFunded ? AppColors.positive : AppColors.billsColor;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(name, style: AppTextStyles.labelMedium)),
              Text(
                '${progressPct.round()}%',
                style: AppTextStyles.labelSmall.copyWith(color: barColor),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: (progressPct / 100).clamp(0.0, 1.0),
              backgroundColor: AppColors.lightBorder,
              valueColor: AlwaysStoppedAnimation(barColor),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${CurrencyFormatter.compact(newTotal, currency: currency)} / ${CurrencyFormatter.compact(billAmount, currency: currency)}',
            style: AppTextStyles.labelSmall
                .copyWith(color: AppColors.lightTextSecondary),
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              reason,
              style: AppTextStyles.labelSmall
                  .copyWith(color: AppColors.lightTextMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _SavingsProgressRow extends StatelessWidget {
  final String name;
  final double progressPct;
  final double newTotal;
  final double target;
  final String currency;
  final String reason;

  const _SavingsProgressRow({
    required this.name,
    required this.progressPct,
    required this.newTotal,
    required this.target,
    required this.currency,
    this.reason = '',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(name, style: AppTextStyles.labelMedium)),
              if (target > 0)
                Text(
                  '${progressPct.round()}%',
                  style: AppTextStyles.labelSmall
                      .copyWith(color: AppColors.savingsColor),
                ),
            ],
          ),
          if (target > 0) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (progressPct / 100).clamp(0.0, 1.0),
                backgroundColor: AppColors.lightBorder,
                valueColor:
                    const AlwaysStoppedAnimation(AppColors.savingsColor),
                minHeight: 4,
              ),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            target > 0
                ? '${CurrencyFormatter.compact(newTotal, currency: currency)} / ${CurrencyFormatter.compact(target, currency: currency)}'
                : CurrencyFormatter.compact(newTotal, currency: currency),
            style: AppTextStyles.labelSmall
                .copyWith(color: AppColors.lightTextSecondary),
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              reason,
              style: AppTextStyles.labelSmall
                  .copyWith(color: AppColors.lightTextMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _InvestmentSuggestionRow extends StatelessWidget {
  final String name;
  final String action;
  final double amountSuggested;
  final String currency;
  final String userActionRequired;

  const _InvestmentSuggestionRow({
    required this.name,
    required this.action,
    required this.amountSuggested,
    required this.currency,
    this.userActionRequired = '',
  });

  @override
  Widget build(BuildContext context) {
    final (badge, badgeColor) = switch (action) {
      'add_to_buffer'       => ('🔒 Buffer', AppColors.lightTextSecondary),
      'top_up'              => ('↑ Top-up', AppColors.investmentsColor),
      'cashflow_injection'  => ('💧 Cashflow', AppColors.savingsColor),
      _                     => ('💧 Cashflow', AppColors.savingsColor),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: AppTextStyles.labelMedium)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badge,
                  style: AppTextStyles.labelSmall.copyWith(color: badgeColor),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                CurrencyFormatter.compact(amountSuggested, currency: currency),
                style: AppTextStyles.amountSmall
                    .copyWith(color: AppColors.investmentsColor),
              ),
            ],
          ),
          if (userActionRequired.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              userActionRequired,
              style: AppTextStyles.labelSmall
                  .copyWith(color: AppColors.lightTextMuted),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Warning tile ──────────────────────────────────────────────────────────────

class _WarningTile extends StatelessWidget {
  final String message;
  const _WarningTile({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_outlined,
              color: AppColors.warning, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style:
                    AppTextStyles.bodySmall.copyWith(color: AppColors.warning)),
          ),
        ],
      ),
    );
  }
}

// ── Status badge ──────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final AllocationStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      AllocationStatus.ok           => (AppColors.positive, Icons.check_circle_outline),
      AllocationStatus.allBillsClear=> (AppColors.positive, Icons.done_all_outlined),
      AllocationStatus.surplus      => (AppColors.info, Icons.north_east),
      AllocationStatus.underfunded  => (AppColors.negative, Icons.warning_amber_outlined),
      AllocationStatus.emergencyMode=> (AppColors.warning, Icons.local_fire_department_outlined),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: AppTextStyles.labelSmall.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
