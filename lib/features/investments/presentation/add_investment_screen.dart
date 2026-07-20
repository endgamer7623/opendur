import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/features/investments/data/investment_repository.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';

// Same dark palette + lime-glow motif as the home, bills and record-income
// screens.
const _bg = Color(0xFF0B0B0D);
const _accentGreen = Color(0xFF1DB954);
const _surface = Color(0x14FFFFFF);

final _invRepoProvider = Provider((_) => InvestmentRepository());

/// Formats digits with thousands commas as the user types — same behaviour
/// as the amount fields on the record-income / add-bill screens.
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

class AddInvestmentScreen extends ConsumerStatefulWidget {
  final InvestmentModel? editInvestment;
  const AddInvestmentScreen({super.key, this.editInvestment});

  @override
  ConsumerState<AddInvestmentScreen> createState() =>
      _AddInvestmentScreenState();
}

class _AddInvestmentScreenState extends ConsumerState<AddInvestmentScreen> {
  final _nameCtrl = TextEditingController();
  final _institutionCtrl = TextEditingController();
  final _capitalCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _unitsCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  AssetType _assetType = AssetType.treasuryBonds;
  InterestRateType _rateType = InterestRateType.annual;
  DateTime _purchaseDate = DateTime.now();
  DateTime? _maturityDate;
  String _currency = 'UGX';
  double _targetPct = 10;
  bool _saving = false;

  bool get _isEditing => widget.editInvestment != null;

  double get _capital =>
      double.tryParse(_capitalCtrl.text.replaceAll(',', '')) ?? 0;
  double get _value =>
      double.tryParse(_valueCtrl.text.replaceAll(',', '')) ?? 0;
  bool get _canSave => _nameCtrl.text.trim().isNotEmpty && _capital > 0;

  @override
  void initState() {
    super.initState();
    final inv = widget.editInvestment;
    if (inv != null) {
      _assetType = inv.assetType;
      _nameCtrl.text = inv.name;
      _institutionCtrl.text = inv.institution;
      _capitalCtrl.text = NumberFormat('#,##0', 'en_US').format(inv.capitalInvested);
      if (inv.currentValue > 0) {
        _valueCtrl.text = NumberFormat('#,##0', 'en_US').format(inv.currentValue);
      }
      _rateCtrl.text = inv.interestRate > 0 ? inv.interestRate.toStringAsFixed(1) : '';
      _unitsCtrl.text = inv.units > 0 ? inv.units.toStringAsFixed(2) : '';
      _priceCtrl.text = inv.pricePerUnit > 0 ? inv.pricePerUnit.toStringAsFixed(2) : '';
      _notesCtrl.text = inv.notes;
      _targetPct = inv.targetAllocationPct > 0 ? inv.targetAllocationPct : 10;
      _rateType = InterestRateType.values.firstWhere(
        (t) => t.name == inv.interestRateType,
        orElse: () => InterestRateType.annual,
      );
      _purchaseDate = inv.purchaseDate;
      _maturityDate = inv.maturityDate;
      _currency = inv.currency;
    }
    for (final c in [_nameCtrl, _capitalCtrl, _valueCtrl]) {
      c.addListener(_onChanged);
    }
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    for (final c in [_nameCtrl, _capitalCtrl, _valueCtrl]) {
      c.removeListener(_onChanged);
    }
    for (final c in [
      _nameCtrl, _institutionCtrl, _capitalCtrl, _valueCtrl,
      _rateCtrl, _unitsCtrl, _priceCtrl, _notesCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(_invRepoProvider);
      final editInv = widget.editInvestment;
      final inv = InvestmentModel(
        id: editInv?.id ?? const Uuid().v4(),
        assetType: _assetType,
        name: _nameCtrl.text.trim(),
        institution: _institutionCtrl.text.trim(),
        capitalInvested: _capital,
        currentValue: _value > 0 ? _value : _capital,
        currency: _currency,
        interestRate: double.tryParse(_rateCtrl.text) ?? 0.0,
        interestRateType: _rateType.name,
        maturityDate: _maturityDate,
        purchaseDate: _purchaseDate,
        units: double.tryParse(_unitsCtrl.text) ?? 0.0,
        pricePerUnit: double.tryParse(_priceCtrl.text) ?? 0.0,
        notes: _notesCtrl.text.trim(),
        targetAllocationPct: _targetPct,
        createdAt: editInv?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      if (editInv != null) {
        await repo.update(inv);
      } else {
        await repo.add(inv);
      }
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.negative),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate({required bool maturity}) async {
    final initial = maturity
        ? (_maturityDate ?? DateTime.now().add(const Duration(days: 365)))
        : _purchaseDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: maturity ? DateTime.now() : DateTime(2000),
      lastDate: maturity
          ? DateTime.now().add(const Duration(days: 365 * 10))
          : DateTime.now(),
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
    if (picked == null) return;
    setState(() => maturity ? _maturityDate = picked : _purchaseDate = picked);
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
                  _CircleButton(icon: Icons.arrow_back_rounded, onTap: () => context.pop()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 4),
              child: Text(
                _isEditing ? 'Edit investment' : 'Add an investment',
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PreviewCard(
                      name: _nameCtrl.text.trim().isEmpty ? 'New investment' : _nameCtrl.text.trim(),
                      institution: _institutionCtrl.text.trim(),
                      assetType: _assetType,
                      amount: _value > 0 ? _value : _capital,
                      currency: _currency,
                    ),
                    const SizedBox(height: 22),
                    const _SectionLabel('Asset type'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in AssetType.values)
                          _PillChip(
                            label: t.label,
                            emoji: t.icon,
                            selected: t == _assetType,
                            color: t.categoryColor,
                            onTap: () => setState(() => _assetType = t),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Name'),
                    const SizedBox(height: 10),
                    _TextField(
                      controller: _nameCtrl,
                      hint: 'e.g. Treasury Bond, MTN Shares',
                      icon: Icons.label_outline_rounded,
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Institution (optional)'),
                    const SizedBox(height: 10),
                    _TextField(
                      controller: _institutionCtrl,
                      hint: 'e.g. Bank of Uganda, Stanbic',
                      icon: Icons.business_outlined,
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Capital invested'),
                    const SizedBox(height: 10),
                    _MoneyField(controller: _capitalCtrl, currency: _currency),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final c in const ['UGX', 'USD', 'JPY'])
                          _PillChip(
                            label: c,
                            selected: c == _currency,
                            color: _accentGreen,
                            onTap: () => setState(() => _currency = c),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Current value (optional — defaults to capital)'),
                    const SizedBox(height: 10),
                    _MoneyField(controller: _valueCtrl, currency: _currency),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      child: _assetType.hasInterestRate
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 20),
                                const _SectionLabel('Interest rate'),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _NumberField(
                                        controller: _rateCtrl,
                                        suffix: '%',
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          for (final t in InterestRateType.values)
                                            _PillChip(
                                              label: t.label,
                                              selected: t == _rateType,
                                              color: _accentGreen,
                                              onTap: () => setState(() => _rateType = t),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      child: _assetType.hasUnits
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 20),
                                const _SectionLabel('Units & price'),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _NumberField(controller: _unitsCtrl, hint: 'Units'),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _NumberField(
                                        controller: _priceCtrl,
                                        hint: 'Price/unit',
                                        prefix: currencySymbol(_currency),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Purchase date'),
                    const SizedBox(height: 10),
                    _DateRow(date: _purchaseDate, onTap: () => _pickDate(maturity: false)),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      child: _assetType.hasMaturityDate
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 20),
                                const _SectionLabel('Maturity date'),
                                const SizedBox(height: 10),
                                _DateRow(
                                  date: _maturityDate,
                                  onTap: () => _pickDate(maturity: true),
                                ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel('Target allocation in portfolio'),
                    const SizedBox(height: 6),
                    _AllocationSlider(
                      pct: _targetPct,
                      color: _assetType.categoryColor,
                      onChanged: (v) => setState(() => _targetPct = v),
                    ),
                    const SizedBox(height: 12),
                    const _SectionLabel('Notes (optional)'),
                    const SizedBox(height: 10),
                    _TextField(
                      controller: _notesCtrl,
                      hint: 'Anything worth remembering about this investment',
                      icon: Icons.notes_rounded,
                      maxLines: 2,
                    ),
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
                label: _isEditing ? 'Slide to save changes' : 'Slide to add investment',
                onConfirm: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String currencySymbol(String currency) {
  switch (currency.toUpperCase()) {
    case 'USD':
      return '\$';
    case 'JPY':
      return '¥';
    default:
      return '$currency ';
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
      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
    );
  }
}

// ── Live preview card — colour-coded by asset category ───────────────────────

class _PreviewCard extends StatelessWidget {
  final String name;
  final String institution;
  final AssetType assetType;
  final double amount;
  final String currency;

  const _PreviewCard({
    required this.name,
    required this.institution,
    required this.assetType,
    required this.amount,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final color = assetType.categoryColor;
    const on = Colors.white;
    final muted = on.withValues(alpha: 0.72);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.alphaBlend(Colors.black.withValues(alpha: 0.16), color)],
        ),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 22, offset: const Offset(0, 10)),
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
            child: Text(assetType.icon, style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: on, fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  institution.isEmpty ? assetType.category : '${assetType.category} • $institution',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Text(
            amount > 0 ? '${NumberFormat('#,##0', 'en_US').format(amount)} $currency' : '— $currency',
            style: TextStyle(color: on, fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

// ── Frosted text field ───────────────────────────────────────────────────────

class _TextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final int maxLines;

  const _TextField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.maxLines = 1,
  });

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
        maxLines: maxLines,
        style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w600),
        cursorColor: _accentGreen,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white38),
          prefixIcon: Icon(icon, color: Colors.white38),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        ),
      ),
    );
  }
}

// ── Money field — white rounded box + grey outline, same as record income ────

class _MoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String currency;
  const _MoneyField({required this.controller, required this.currency});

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
            style: const TextStyle(color: Colors.black54, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [_ThousandsInputFormatter()],
              style: const TextStyle(
                color: Colors.black,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
              cursorColor: _accentGreen,
              decoration: const InputDecoration(
                hintText: '0',
                hintStyle: TextStyle(color: Colors.black26, fontSize: 26, fontWeight: FontWeight.w800),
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

// ── Plain decimal number field (rate / units / price) ─────────────────────────

class _NumberField extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final String? prefix;
  final String? suffix;

  const _NumberField({required this.controller, this.hint, this.prefix, this.suffix});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          if (prefix != null) ...[
            Text(prefix!, style: const TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700),
              cursorColor: _accentGreen,
              decoration: InputDecoration(
                hintText: hint ?? '0',
                hintStyle: const TextStyle(color: Colors.white38),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (suffix != null)
            Text(suffix!, style: const TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── Pill chip ─────────────────────────────────────────────────────────────────

class _PillChip extends StatelessWidget {
  final String label;
  final String? emoji;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _PillChip({
    required this.label,
    this.emoji,
    required this.selected,
    required this.color,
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
          color: selected ? color.withValues(alpha: 0.18) : _surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? color : Colors.white.withValues(alpha: 0.08)),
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
                color: selected ? color : Colors.white70,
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
  final DateTime? date;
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
              decoration: BoxDecoration(color: _accentGreen.withValues(alpha: 0.16), shape: BoxShape.circle),
              child: const Icon(Icons.calendar_today_outlined, color: _accentGreen, size: 17),
            ),
            const SizedBox(width: 14),
            Text(
              date != null ? '${date!.day}/${date!.month}/${date!.year}' : 'Not set',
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

// ── Allocation slider ─────────────────────────────────────────────────────────

class _AllocationSlider extends StatelessWidget {
  final double pct;
  final Color color;
  final ValueChanged<double> onChanged;

  const _AllocationSlider({required this.pct, required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: color,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.12),
                thumbColor: Colors.white,
                overlayColor: color.withValues(alpha: 0.2),
                trackHeight: 4,
              ),
              child: Slider(
                value: pct.clamp(0, 100),
                min: 0,
                max: 100,
                divisions: 20,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              '${pct.round()}%',
              textAlign: TextAlign.end,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Slide-to-save bar ────────────────────────────────────────────────────────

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
                          : (widget.enabled ? widget.label : 'Name and capital required'),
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
