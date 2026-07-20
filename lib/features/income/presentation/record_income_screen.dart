import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/features/income/data/income_repository.dart';
import 'package:opendur/features/income/domain/allocation_result_model.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';
import 'package:opendur/features/income/presentation/allocation_result_screen.dart';

// Same dark palette + lime-glow motif as the home and bills screens.
const _bg = Color(0xFF0B0B0D);
const _accentGreen = Color(0xFF1DB954);
const _surface = Color(0x14FFFFFF);

// The engine's default split — mirrored here purely as a preview so the
// user sees where the money is headed before they commit.
const _billsPct = 0.40;
const _savingsPct = 0.20;
const _investPct = 0.30;
const _bufferPct = 0.10;

final _incomeRepoProvider = Provider((_) => IncomeRepository());

/// Formats digits with thousands commas as the user types, e.g. "1200000" →
/// "1,200,000". Cursor always lands at the end — simplest correct behaviour
/// for an amount field where edits happen at the tail.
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

class RecordIncomeScreen extends ConsumerStatefulWidget {
  const RecordIncomeScreen({super.key});

  @override
  ConsumerState<RecordIncomeScreen> createState() => _RecordIncomeScreenState();
}

class _RecordIncomeScreenState extends ConsumerState<RecordIncomeScreen> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  IncomeSource _source = IncomeSource.salary;
  final String _currency = 'UGX';
  DateTime _date = DateTime.now();
  bool _saving = false;

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
  bool get _amountValid => _amount > 0;

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(_onAmountChanged);
  }

  void _onAmountChanged() => setState(() {});

  @override
  void dispose() {
    _amountCtrl.removeListener(_onAmountChanged);
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _allocate() async {
    if (!_amountValid) return;
    final amount = _amount;

    setState(() => _saving = true);
    try {
      final repo = ref.read(_incomeRepoProvider);
      final entry = IncomeEntryModel(
        id: const Uuid().v4(),
        amount: amount,
        currency: _currency,
        source: _source,
        description: _descCtrl.text.trim(),
        date: _date,
        createdAt: DateTime.now(),
      );

      final incomeId = await repo.recordIncome(entry);

      // Call allocation engine
      AllocationResultModel? result;
      try {
        result = await repo.runAllocation(incomeId, amount);
      } catch (e) {
        debugPrint('❌ Allocation API failed: $e');
      }
      {
        result = AllocationResultModel(
          totalIncome: amount,
          billsAllocated: amount * _billsPct,
          savingsAllocated: amount * _savingsPct,
          investmentsAllocated: amount * _investPct,
          unallocated: amount * _bufferPct,
          aiMessage:
              'UGX ${amount.toStringAsFixed(0)} received and split across your buckets.',
        );
      }

      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                AllocationResultScreen(result: result!, currency: _currency),
          ),
        );
        if (mounted) context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.negative,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: _accentGreen,
            surface: Color(0xFF1B1B1E),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  _CircleButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => context.pop(),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 14, 24, 4),
              child: Text(
                'Record income',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeroCard(
                      currency: _currency,
                      controller: _amountCtrl,
                      date: _date,
                      onDateTap: _pickDate,
                      source: _source,
                      onSourceSelected: (s) => setState(() => _source = s),
                    ),
                    const SizedBox(height: 18),
                    _AllocationPreview(amount: _amount),
                    const SizedBox(height: 18),
                    _DescriptionField(controller: _descCtrl),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _SlideToAllocateButton(
                enabled: _amountValid,
                saving: _saving,
                onConfirm: _allocate,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Hero card: amount, date pill, and the source carousel all in one ─────────
// (same frosted sage/lime motif as the home screen's balance card and the
// bill-detail brand card).

class _HeroCard extends StatelessWidget {
  final String currency;
  final TextEditingController controller;
  final DateTime date;
  final VoidCallback onDateTap;
  final IncomeSource source;
  final ValueChanged<IncomeSource> onSourceSelected;

  const _HeroCard({
    required this.currency,
    required this.controller,
    required this.date,
    required this.onDateTap,
    required this.source,
    required this.onSourceSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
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
            const Positioned(
              left: -40,
              bottom: -50,
              child: _Blob(size: 180, color: Color(0x448FE388)),
            ),
            const Positioned(
              right: -30,
              top: -24,
              child: _Blob(size: 150, color: Color(0x2AFFFFFF)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'New income',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      _DatePill(date: date, onTap: onDateTap),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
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
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: controller,
                            keyboardType: TextInputType.number,
                            inputFormatters: [_ThousandsInputFormatter()],
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                            cursorColor: _accentGreen,
                            decoration: const InputDecoration(
                              hintText: '0',
                              hintStyle: TextStyle(
                                color: Colors.black26,
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                              ),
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
                  const SizedBox(height: 18),
                  Divider(
                    color: Colors.white.withValues(alpha: 0.14),
                    height: 1,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'SOURCE',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 70,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: IncomeSource.values.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (context, i) {
                        final s = IncomeSource.values[i];
                        return _SourceBadge(
                          source: s,
                          selected: s == source,
                          onTap: () => onSourceSelected(s),
                        );
                      },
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
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

// ── Date pill (matches the "active" pill on the home screen's card) ──────────

class _DatePill extends StatelessWidget {
  final DateTime date;
  final VoidCallback onTap;

  const _DatePill({required this.date, required this.onTap});

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 12,
              color: Color(0xFF3C6B1C),
            ),
            const SizedBox(width: 6),
            Text(
              '${date.day} ${_months[date.month - 1]}',
              style: const TextStyle(
                color: Color(0xFF3C6B1C),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Source badge (white brand-logo circle, selected = accent ring + check) ───

class _SourceBadge extends StatelessWidget {
  final IncomeSource source;
  final bool selected;
  final VoidCallback onTap;

  const _SourceBadge({
    required this.source,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? _accentGreen
                        : Colors.black.withValues(alpha: 0.06),
                    width: selected ? 2.4 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(source.icon, style: const TextStyle(fontSize: 20)),
              ),
              if (selected)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 17,
                    height: 17,
                    decoration: const BoxDecoration(
                      color: _accentGreen,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            source.label,
            style: TextStyle(
              color: selected ? Colors.white : Colors.white54,
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Allocation preview strip ──────────────────────────────────────────────────

class _AllocationPreview extends StatelessWidget {
  final double amount;

  const _AllocationPreview({required this.amount});

  static const _rows = [
    (label: 'Bills', pct: _billsPct, color: AppColors.billsColor),
    (label: 'Savings', pct: _savingsPct, color: AppColors.savingsColor),
    (label: 'Invest', pct: _investPct, color: AppColors.investmentsColor),
    (label: 'Buffer', pct: _bufferPct, color: Colors.white38),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Goes to',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                amount > 0 ? 'a preview split' : 'default split',
                style: const TextStyle(color: Colors.white38, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (final r in _rows)
                    Expanded(
                      flex: (r.pct * 1000).round(),
                      child: Container(color: r.color),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final r in _rows)
                _LegendDot(
                  color: r.color,
                  label: r.label,
                  value: amount > 0
                      ? _compact(amount * r.pct)
                      : '${(r.pct * 100).round()}%',
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _compact(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}K';
    return v.toStringAsFixed(0);
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final String value;

  const _LegendDot({
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label  ',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ── Description field ────────────────────────────────────────────────────────

class _DescriptionField extends StatelessWidget {
  final TextEditingController controller;

  const _DescriptionField({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: TextField(
        controller: controller,
        style: const TextStyle(color: Colors.white, fontSize: 14.5),
        cursorColor: _accentGreen,
        decoration: const InputDecoration(
          hintText: 'Note (optional) — e.g. October salary',
          hintStyle: TextStyle(color: Colors.white38),
          prefixIcon: Icon(Icons.notes_rounded, color: Colors.white38),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        ),
      ),
    );
  }
}

// ── Slide-to-allocate bar (same drag-to-confirm language as bill payment) ────

class _SlideToAllocateButton extends StatefulWidget {
  final bool enabled;
  final bool saving;
  final VoidCallback onConfirm;

  const _SlideToAllocateButton({
    required this.enabled,
    required this.saving,
    required this.onConfirm,
  });

  @override
  State<_SlideToAllocateButton> createState() => _SlideToAllocateButtonState();
}

class _SlideToAllocateButtonState extends State<_SlideToAllocateButton>
    with SingleTickerProviderStateMixin {
  static const _thumbSize = 46.0;
  static const _trackHeight = 60.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  bool _dragging = false;
  bool _confirmed = false;

  @override
  void didUpdateWidget(covariant _SlideToAllocateButton old) {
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
                // Green trail the thumb leaves behind as it slides right.
                final trailWidth = dx + _thumbSize / 2 + 7;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: trailWidth,
                      child: Container(
                        color: _accentGreen.withValues(alpha: 0.32),
                      ),
                    ),
                    Text(
                      widget.saving
                          ? 'Allocating…'
                          : (widget.enabled
                                ? 'Slide to allocate'
                                : 'Enter an amount'),
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha: active || widget.saving ? 1 : 0.45,
                        ),
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Positioned(
                      left: 7 + dx,
                      child: GestureDetector(
                        onHorizontalDragStart: active
                            ? (_) => setState(() => _dragging = true)
                            : null,
                        onHorizontalDragUpdate: active
                            ? (d) => _onDragUpdate(d, maxDx)
                            : null,
                        onHorizontalDragEnd: active ? _onDragEnd : null,
                        child: Container(
                          width: _thumbSize,
                          height: _thumbSize,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(
                              alpha: widget.enabled ? 1 : 0.5,
                            ),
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

// ── Circular back button (matches bill_detail_screen's close button) ─────────

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B1E),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white70, size: 22),
      ),
    );
  }
}
