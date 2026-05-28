import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/auth/domain/user_model.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

class AllocationRulesScreen extends ConsumerStatefulWidget {
  const AllocationRulesScreen({super.key});

  @override
  ConsumerState<AllocationRulesScreen> createState() =>
      _AllocationRulesScreenState();
}

class _AllocationRulesScreenState
    extends ConsumerState<AllocationRulesScreen> {
  // Bills settings
  int _billsDaysWindow = 30;
  bool _alwaysFundBillsFirst = true;

  // Savings settings
  final _savingsTargetCtrl = TextEditingController();
  int _savingsTargetMonths = 3;
  bool _blockInvestmentsIfSavingsLow = true;

  // Investment weights
  late Map<String, double> _weights;
  bool _autoAllocate = true;

  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final rules =
        ref.read(userProfileProvider).valueOrNull?.allocationRules ??
            const AllocationRules();
    _billsDaysWindow = rules.billsDueDaysWindow;
    _alwaysFundBillsFirst = true;
    _savingsTargetMonths = rules.savingsTargetMonths;
    _blockInvestmentsIfSavingsLow =
        rules.blockInvestmentsIfSavingsBelowTarget;
    _autoAllocate = rules.autoAllocate;
    _weights = Map<String, double>.from(rules.investmentWeights);
    _savingsTargetCtrl.text = '';
  }

  @override
  void dispose() {
    _savingsTargetCtrl.dispose();
    super.dispose();
  }

  double get _weightsTotal =>
      _weights.values.fold(0, (s, v) => s + v);
  bool get _weightsValid => (_weightsTotal - 100).abs() < 0.5;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: OpenDurAppBar(
        title: 'Allocation Rules',
        actions: [
          if (_dirty)
            TextButton(
              onPressed: _save,
              child: const Text('Save',
                  style: TextStyle(color: AppColors.cardGradientStart)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Bills Vault ──────────────────────────────────────────────
          _sectionCard(
            title: '🧾 Bills Vault',
            color: AppColors.billsColor,
            children: [
              _row('Fund bills due within (days)',
                  trailing: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: _billsDaysWindow > 7
                            ? () => setState(() {
                                  _billsDaysWindow -= 7;
                                  _dirty = true;
                                })
                            : null,
                      ),
                      Text('$_billsDaysWindow',
                          style: AppTextStyles.amountSmall),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setState(() {
                          _billsDaysWindow += 7;
                          _dirty = true;
                        }),
                      ),
                    ],
                  )),
              _switch('Always fund bills first', _alwaysFundBillsFirst,
                  (v) => setState(() {
                        _alwaysFundBillsFirst = v;
                        _dirty = true;
                      })),
            ],
          ),
          const SizedBox(height: 12),

          // ── Savings Core ──────────────────────────────────────────────
          _sectionCard(
            title: '🏦 Savings Core',
            color: AppColors.savingsColor,
            children: [
              _row('Emergency fund target (months)',
                  trailing: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: _savingsTargetMonths > 1
                            ? () => setState(() {
                                  _savingsTargetMonths--;
                                  _dirty = true;
                                })
                            : null,
                      ),
                      Text('$_savingsTargetMonths',
                          style: AppTextStyles.amountSmall),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setState(() {
                          _savingsTargetMonths++;
                          _dirty = true;
                        }),
                      ),
                    ],
                  )),
              _switch(
                'Block investments if savings below target',
                _blockInvestmentsIfSavingsLow,
                (v) => setState(() {
                  _blockInvestmentsIfSavingsLow = v;
                  _dirty = true;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Investment Wallet ─────────────────────────────────────────
          _sectionCard(
            title: '📈 Investment Wallet',
            color: AppColors.investmentsColor,
            children: [
              // Live total indicator
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: _weightsValid
                      ? AppColors.positive.withValues(alpha: 0.1)
                      : AppColors.negative.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _weightsValid
                        ? AppColors.positive.withValues(alpha: 0.3)
                        : AppColors.negative.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total allocation',
                        style: AppTextStyles.labelMedium),
                    Text(
                      '${_weightsTotal.round()}% ${_weightsValid ? '✓' : '(must be 100%)'}',
                      style: AppTextStyles.amountSmall.copyWith(
                        color: _weightsValid
                            ? AppColors.positive
                            : AppColors.negative,
                      ),
                    ),
                  ],
                ),
              ),

              ...AssetType.values.map(
                (t) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(t.icon,
                          style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(t.label.split(' ').take(2).join(' '),
                                    style: AppTextStyles.labelMedium),
                                Text(
                                  '${(_weights[t.apiKey] ?? 0).round()}%',
                                  style: AppTextStyles.amountTiny
                                      .copyWith(
                                          color: t.categoryColor),
                                ),
                              ],
                            ),
                            Slider(
                              value: (_weights[t.apiKey] ?? 0).clamp(0, 100),
                              min: 0,
                              max: 40,
                              divisions: 40,
                              activeColor: t.categoryColor,
                              inactiveColor: AppColors.lightBorder,
                              onChanged: (v) => setState(() {
                                _weights[t.apiKey] = v;
                                _dirty = true;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Auto-allocate ─────────────────────────────────────────────
          _sectionCard(
            title: '⚡ Automation',
            children: [
              _switch(
                'Auto-allocate when income is recorded',
                _autoAllocate,
                (v) => setState(() {
                  _autoAllocate = v;
                  _dirty = true;
                }),
              ),
            ],
          ),

          const SizedBox(height: 24),
          if (_dirty)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _weightsValid ? _save : null,
                child: const Text('Save Changes'),
              ),
            ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    Color? color,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color?.withValues(alpha: 0.3) ?? AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(title,
                style: AppTextStyles.headlineSmall.copyWith(color: color)),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, {required Widget trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
              child: Text(label, style: AppTextStyles.bodyMedium)),
          trailing,
        ],
      ),
    );
  }

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: AppTextStyles.bodyMedium),
      value: value,
      onChanged: onChanged,
    );
  }

  void _save() {
    // TODO: persist to Firestore via user profile update
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Allocation rules saved')),
    );
    setState(() => _dirty = false);
  }
}
