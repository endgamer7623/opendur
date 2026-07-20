import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/features/bills/data/bill_repository.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/bills/presentation/widgets/bill_brand.dart';

// Same dark palette + lime-glow motif as the home, bills and record-income
// screens.
const _bg = Color(0xFF0B0B0D);
const _accentGreen = Color(0xFF1DB954);
const _surface = Color(0x14FFFFFF);

final _billRepoProvider = Provider((_) => BillRepository());

/// Formats digits with thousands commas as the user types — same behaviour
/// as the amount field on the record-income screen.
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

class AddBillScreen extends ConsumerStatefulWidget {
  final BillModel? editBill;
  const AddBillScreen({super.key, this.editBill});

  @override
  ConsumerState<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends ConsumerState<AddBillScreen> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  BillFrequency _frequency = BillFrequency.monthly;
  BillCategory _category = BillCategory.other;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  int _reminderDays = 3;
  bool _autoPay = false;
  String _currency = 'UGX';
  bool _saving = false;

  bool get _isEditing => widget.editBill != null;

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
  bool get _canSave => _nameCtrl.text.trim().isNotEmpty && _amount > 0;

  @override
  void initState() {
    super.initState();
    if (widget.editBill != null) {
      final b = widget.editBill!;
      _nameCtrl.text = b.name;
      _amountCtrl.text = NumberFormat('#,##0', 'en_US').format(b.amount);
      _notesCtrl.text = b.notes;
      _frequency = b.frequency;
      _category = b.category;
      _dueDate = b.nextDueDate;
      _reminderDays = b.reminderDaysBefore;
      _autoPay = b.autoPay;
      _currency = b.currency;
    }
    _nameCtrl.addListener(_onFieldChanged);
    _amountCtrl.addListener(_onFieldChanged);
  }

  void _onFieldChanged() => setState(() {});

  @override
  void dispose() {
    _nameCtrl.removeListener(_onFieldChanged);
    _amountCtrl.removeListener(_onFieldChanged);
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(_billRepoProvider);
      final bill = BillModel(
        id: widget.editBill?.id ?? const Uuid().v4(),
        name: _nameCtrl.text.trim(),
        amount: _amount,
        currency: _currency,
        frequency: _frequency,
        nextDueDate: _dueDate,
        category: _category,
        reminderDaysBefore: _reminderDays,
        autoPay: _autoPay,
        notes: _notesCtrl.text.trim(),
        createdAt: widget.editBill?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      if (_isEditing) {
        await repo.update(bill);
      } else {
        await repo.add(bill);
      }
      if (mounted) context.pop();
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
      initialDate: _dueDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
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
    if (picked != null) setState(() => _dueDate = picked);
  }

  /// A draft bill built purely from current form state, used only to feed
  /// the live preview card + brand detection — never persisted.
  BillModel get _draftBill => BillModel(
    id: 'draft',
    name: _nameCtrl.text.trim().isEmpty ? 'New bill' : _nameCtrl.text.trim(),
    amount: _amount,
    currency: _currency,
    frequency: _frequency,
    nextDueDate: _dueDate,
    category: _category,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  @override
  Widget build(BuildContext context) {
    final draft = _draftBill;
    final brand = brandFor(draft);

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
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 4),
              child: Text(
                _isEditing ? 'Edit bill' : 'Add a bill',
                style: const TextStyle(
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
                    _PreviewCard(bill: draft, brand: brand),
                    const SizedBox(height: 22),
                    const _SectionLabel('Bill name'),
                    const SizedBox(height: 10),
                    _NameField(controller: _nameCtrl),
                    const SizedBox(height: 20),
                    const _SectionLabel('Amount'),
                    const SizedBox(height: 10),
                    _AmountField(controller: _amountCtrl, currency: _currency),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final c in const ['UGX', 'USD', 'JPY'])
                          _PillChip(
                            label: c,
                            selected: c == _currency,
                            onTap: () => setState(() => _currency = c),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Category'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in BillCategory.values)
                          _PillChip(
                            label: c.label,
                            emoji: c.icon,
                            selected: c == _category,
                            onTap: () => setState(() => _category = c),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Repeats'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in BillFrequency.values)
                          _PillChip(
                            label: f.label,
                            selected: f == _frequency,
                            onTap: () => setState(() => _frequency = f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Due date'),
                    const SizedBox(height: 10),
                    _DateRow(date: _dueDate, onTap: _pickDate),
                    const SizedBox(height: 20),
                    const _SectionLabel('Remind me before'),
                    const SizedBox(height: 10),
                    _ReminderRow(
                      days: _reminderDays,
                      onChanged: (v) => setState(() => _reminderDays = v),
                    ),
                    const SizedBox(height: 20),
                    _AutoPayRow(
                      value: _autoPay,
                      onChanged: (v) => setState(() => _autoPay = v),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Notes (optional)'),
                    const SizedBox(height: 10),
                    _NotesField(controller: _notesCtrl),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _SlideToSaveButton(
                enabled: _canSave,
                saving: _saving,
                label: _isEditing ? 'Slide to save changes' : 'Slide to add bill',
                onConfirm: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

// ── Live brand preview card (mirrors bill_detail_screen's brand card) ────────

class _PreviewCard extends StatelessWidget {
  final BillModel bill;
  final BillBrand brand;

  const _PreviewCard({required this.bill, required this.brand});

  @override
  Widget build(BuildContext context) {
    final on = brand.onColor;
    final muted = on.withValues(alpha: 0.72);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [brand.color, Color.alphaBlend(Colors.black.withValues(alpha: 0.14), brand.color)],
        ),
        boxShadow: [
          BoxShadow(
            color: brand.color.withValues(alpha: 0.3),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
            ),
            alignment: Alignment.center,
            child: brand.asset != null
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: Image.asset(
                      brand.asset!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Text(bill.category.icon, style: const TextStyle(fontSize: 20)),
                    ),
                  )
                : Text(bill.category.icon, style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bill.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: on,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${bill.frequency.label}  •  due ${_shortDate(bill.nextDueDate)}',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Text(
            bill.amount > 0
                ? '${NumberFormat('#,##0', 'en_US').format(bill.amount)} ${bill.currency}'
                : '— ${bill.currency}',
            style: TextStyle(
              color: on,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  String _shortDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }
}

// ── Name field ────────────────────────────────────────────────────────────────

class _NameField extends StatelessWidget {
  final TextEditingController controller;
  const _NameField({required this.controller});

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
        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
        cursorColor: _accentGreen,
        decoration: const InputDecoration(
          hintText: 'e.g. Netflix, Rent, Water bill',
          hintStyle: TextStyle(color: Colors.white38),
          prefixIcon: Icon(Icons.receipt_long_rounded, color: Colors.white38),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        ),
      ),
    );
  }
}

// ── Amount field — white rounded box + grey outline, same as record income ───

class _AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String currency;
  const _AmountField({required this.controller, required this.currency});

  @override
  Widget build(BuildContext context) {
    return Container(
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
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 18,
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
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
              cursorColor: _accentGreen,
              decoration: const InputDecoration(
                hintText: '0',
                hintStyle: TextStyle(color: Colors.black26, fontSize: 30, fontWeight: FontWeight.w800),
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
    );
  }
}

// ── Pill chip (currency / category / frequency selector) ─────────────────────

class _PillChip extends StatelessWidget {
  final String label;
  final String? emoji;
  final bool selected;
  final VoidCallback onTap;

  const _PillChip({
    required this.label,
    this.emoji,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _accentGreen.withValues(alpha: 0.18) : _surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? _accentGreen : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji != null) ...[
              Text(emoji!, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? _accentGreen : Colors.white70,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Date row ──────────────────────────────────────────────────────────────

class _DateRow extends StatelessWidget {
  final DateTime date;
  final VoidCallback onTap;
  const _DateRow({required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _accentGreen.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.calendar_today_outlined, color: _accentGreen, size: 17),
            ),
            const SizedBox(width: 14),
            Text(
              '${date.day}/${date.month}/${date.year}',
              style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 22),
          ],
        ),
      ),
    );
  }
}

// ── Reminder stepper ──────────────────────────────────────────────────────────

class _ReminderRow extends StatelessWidget {
  final int days;
  final ValueChanged<int> onChanged;
  const _ReminderRow({required this.days, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Text(
            days == 0 ? 'On the due date' : '$days day${days == 1 ? '' : 's'} before',
            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          _StepButton(
            icon: Icons.remove_rounded,
            onTap: days > 0 ? () => onChanged(days - 1) : null,
          ),
          const SizedBox(width: 10),
          _StepButton(icon: Icons.add_rounded, onTap: () => onChanged(days + 1)),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _StepButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: enabled ? 0.10 : 0.04),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 17, color: enabled ? Colors.white : Colors.white24),
      ),
    );
  }
}

// ── Auto-pay row ──────────────────────────────────────────────────────────────

class _AutoPayRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _AutoPayRow({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-pay',
                  style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 2),
                Text(
                  'Mark as paid automatically on the due date',
                  style: TextStyle(color: Colors.white38, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: _accentGreen,
            inactiveThumbColor: Colors.white54,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.12),
          ),
        ],
      ),
    );
  }
}

// ── Notes field ───────────────────────────────────────────────────────────────

class _NotesField extends StatelessWidget {
  final TextEditingController controller;
  const _NotesField({required this.controller});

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
        maxLines: 2,
        style: const TextStyle(color: Colors.white, fontSize: 14.5),
        cursorColor: _accentGreen,
        decoration: const InputDecoration(
          hintText: 'Anything worth remembering about this bill',
          hintStyle: TextStyle(color: Colors.white38),
          prefixIcon: Icon(Icons.notes_rounded, color: Colors.white38),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        ),
      ),
    );
  }
}

// ── Slide-to-save bar (same drag-to-confirm language as bills + income) ──────

class _SlideToSaveButton extends StatefulWidget {
  final bool enabled;
  final bool saving;
  final String label;
  final VoidCallback onConfirm;

  const _SlideToSaveButton({
    required this.enabled,
    required this.saving,
    required this.label,
    required this.onConfirm,
  });

  @override
  State<_SlideToSaveButton> createState() => _SlideToSaveButtonState();
}

class _SlideToSaveButtonState extends State<_SlideToSaveButton>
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
  void didUpdateWidget(covariant _SlideToSaveButton old) {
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
                          ? 'Saving…'
                          : (widget.enabled ? widget.label : 'Name and amount required'),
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

// ── Circular back button ─────────────────────────────────────────────────────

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
        decoration: const BoxDecoration(color: Color(0xFF1B1B1E), shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white70, size: 22),
      ),
    );
  }
}
