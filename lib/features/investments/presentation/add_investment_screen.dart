import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/investments/data/investment_repository.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

final _invRepoProvider = Provider((_) => InvestmentRepository());

class AddInvestmentScreen extends ConsumerStatefulWidget {
  final InvestmentModel? editInvestment;
  const AddInvestmentScreen({super.key, this.editInvestment});

  @override
  ConsumerState<AddInvestmentScreen> createState() =>
      _AddInvestmentScreenState();
}

class _AddInvestmentScreenState
    extends ConsumerState<AddInvestmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _institutionCtrl = TextEditingController();
  final _capitalCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _unitsCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _targetPctCtrl = TextEditingController();

  AssetType _assetType = AssetType.treasuryBonds;
  InterestRateType _rateType = InterestRateType.annual;
  DateTime _purchaseDate = DateTime.now();
  DateTime? _maturityDate;
  String _currency = 'UGX';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final inv = widget.editInvestment;
    if (inv != null) {
      _assetType = inv.assetType;
      _nameCtrl.text = inv.name;
      _institutionCtrl.text = inv.institution;
      _capitalCtrl.text = inv.capitalInvested.toStringAsFixed(0);
      _valueCtrl.text = inv.currentValue.toStringAsFixed(0);
      _rateCtrl.text = inv.interestRate > 0
          ? inv.interestRate.toStringAsFixed(1)
          : '';
      _unitsCtrl.text = inv.units > 0 ? inv.units.toStringAsFixed(0) : '';
      _priceCtrl.text =
          inv.pricePerUnit > 0 ? inv.pricePerUnit.toStringAsFixed(2) : '';
      _notesCtrl.text = inv.notes;
      _targetPctCtrl.text = inv.targetAllocationPct > 0
          ? inv.targetAllocationPct.toStringAsFixed(0)
          : '';
      _rateType = InterestRateType.values.firstWhere(
            (t) => t.name == inv.interestRateType,
            orElse: () => InterestRateType.annual,
          );
      _purchaseDate = inv.purchaseDate;
      _maturityDate = inv.maturityDate;
      _currency = inv.currency;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl, _institutionCtrl, _capitalCtrl, _valueCtrl,
      _rateCtrl, _unitsCtrl, _priceCtrl, _notesCtrl, _targetPctCtrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(_invRepoProvider);
      final editInv = widget.editInvestment;
      final inv = InvestmentModel(
        id: editInv?.id ?? const Uuid().v4(),
        assetType: _assetType,
        name: _nameCtrl.text.trim(),
        institution: _institutionCtrl.text.trim(),
        capitalInvested:
            double.parse(_capitalCtrl.text.replaceAll(',', '')),
        currentValue: _valueCtrl.text.isNotEmpty
            ? double.parse(_valueCtrl.text.replaceAll(',', ''))
            : double.parse(_capitalCtrl.text.replaceAll(',', '')),
        currency: _currency,
        interestRate:
            double.tryParse(_rateCtrl.text) ?? 0.0,
        interestRateType: _rateType.name,
        maturityDate: _maturityDate,
        purchaseDate: _purchaseDate,
        units: double.tryParse(_unitsCtrl.text) ?? 0.0,
        pricePerUnit: double.tryParse(_priceCtrl.text) ?? 0.0,
        notes: _notesCtrl.text.trim(),
        targetAllocationPct:
            double.tryParse(_targetPctCtrl.text) ?? 0.0,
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
          SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppColors.negative),
        );
      }
    } finally {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.editInvestment != null;

    return Scaffold(
      appBar: OpenDurAppBar(
        title: isEditing ? 'Edit Investment' : 'Add Investment',
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // ── Asset type selector ────────────────────────────────────
            Text('Asset Type', style: AppTextStyles.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AssetType.values.map((t) {
                final selected = t == _assetType;
                return GestureDetector(
                  onTap: () => setState(() => _assetType = t),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected
                          ? t.categoryColor.withValues(alpha: 0.15)
                          : AppColors.lightSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? t.categoryColor
                            : AppColors.lightBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t.icon,
                            style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 6),
                        Text(t.label.split(' ').take(2).join(' '),
                            style: AppTextStyles.labelSmall.copyWith(
                              color: selected
                                  ? t.categoryColor
                                  : AppColors.lightTextPrimary,
                            )),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            _tf(_nameCtrl, 'Name / Description',
                Icons.label_outline),
            const SizedBox(height: 14),
            _tf(_institutionCtrl, 'Institution', Icons.business_outlined),
            const SizedBox(height: 14),

            Row(children: [
              Expanded(
                flex: 3,
                child: _tf(_capitalCtrl, 'Capital Invested',
                    Icons.attach_money,
                    required: true,
                    numeric: true),
              ),
              const SizedBox(width: 10),
              Flexible(
                flex: 1,
                child: DropdownButtonFormField<String>(
                  value: _currency,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ccy'),
                  items: ['UGX', 'USD', 'JPY']
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v!),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            _tf(_valueCtrl, 'Current Value (leave blank = capital)',
                Icons.trending_up_outlined,
                numeric: true),
            const SizedBox(height: 14),

            // ── Dynamic fields ─────────────────────────────────────────
            if (_assetType.hasInterestRate) ...[
              Row(children: [
                Expanded(
                  flex: 2,
                  child: _tf(
                    _rateCtrl, 'Interest Rate (%)',
                    Icons.percent,
                    numeric: true,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  flex: 2,
                  child: DropdownButtonFormField<InterestRateType>(
                    value: _rateType,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: InterestRateType.values
                        .map((t) => DropdownMenuItem(
                            value: t, child: Text(t.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _rateType = v!),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
            ],

            if (_assetType.hasUnits) ...[
              Row(children: [
                Expanded(
                    child: _tf(_unitsCtrl, 'Units', Icons.numbers,
                        numeric: true)),
                const SizedBox(width: 10),
                Expanded(
                    child: _tf(_priceCtrl, 'Price/Unit',
                        Icons.monetization_on_outlined,
                        numeric: true)),
              ]),
              const SizedBox(height: 14),
            ],

            // ── Dates ─────────────────────────────────────────────────
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Purchase Date'),
              subtitle: Text(
                  '${_purchaseDate.day}/${_purchaseDate.month}/${_purchaseDate.year}'),
              trailing: const Icon(Icons.calendar_today_outlined,
                  color: AppColors.cardGradientStart),
              onTap: () async {
                final p = await showDatePicker(
                  context: context,
                  initialDate: _purchaseDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (p != null) setState(() => _purchaseDate = p);
              },
            ),

            if (_assetType.hasMaturityDate) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Maturity Date'),
                subtitle: _maturityDate != null
                    ? Text(
                        '${_maturityDate!.day}/${_maturityDate!.month}/${_maturityDate!.year}')
                    : const Text('Not set'),
                trailing: const Icon(Icons.event_outlined,
                    color: AppColors.cardGradientStart),
                onTap: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: _maturityDate ??
                        DateTime.now()
                            .add(const Duration(days: 365)),
                    firstDate: DateTime.now(),
                    lastDate:
                        DateTime.now().add(const Duration(days: 365 * 10)),
                  );
                  if (p != null) setState(() => _maturityDate = p);
                },
              ),
            ],

            const SizedBox(height: 8),
            _tf(_targetPctCtrl, 'Target allocation % in portfolio',
                Icons.pie_chart_outline,
                numeric: true),
            const SizedBox(height: 14),
            _tf(_notesCtrl, 'Notes (optional)', Icons.notes,
                maxLines: 3),

            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.lightBg),
                      )
                    : Text(
                        isEditing ? 'Save Changes' : 'Add Investment'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tf(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    bool required = false,
    bool numeric = false,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
      ),
      validator: required
          ? (v) => v == null || v.isEmpty ? 'Required' : null
          : null,
    );
  }
}
