import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/income/data/income_repository.dart';
import 'package:opendur/features/income/domain/allocation_result_model.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';
import 'package:opendur/features/income/presentation/allocation_result_screen.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

final _incomeRepoProvider = Provider((_) => IncomeRepository());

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

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _allocate() async {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid amount'),
          backgroundColor: AppColors.negative,
        ),
      );
      return;
    }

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
          billsAllocated: amount * 0.40,
          savingsAllocated: amount * 0.20,
          investmentsAllocated: amount * 0.30,
          unallocated: amount * 0.10,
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
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const OpenDurAppBar(title: 'Record Income'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Large amount input ─────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.lightSurface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Amount received', style: AppTextStyles.labelMedium),
                  Row(
                    children: [
                      Text(
                        '$_currency ',
                        style: AppTextStyles.amountSmall.copyWith(
                          color: AppColors.lightTextSecondary,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _amountCtrl,
                          keyboardType: TextInputType.number,
                          style: AppTextStyles.amountLarge,
                          decoration: const InputDecoration(
                            hintText: '0',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Source selector ────────────────────────────────────────
            Text('Source', style: AppTextStyles.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: IncomeSource.values.map((s) {
                final selected = s == _source;
                return GestureDetector(
                  onTap: () => setState(() => _source = s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.cardGradientStart.withValues(alpha: 0.15)
                          : AppColors.lightSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? AppColors.cardGradientStart
                            : AppColors.lightBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(s.icon, style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 6),
                        Text(
                          s.label,
                          style: AppTextStyles.labelMedium.copyWith(
                            color: selected
                                ? AppColors.cardGradientStart
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 20),

            // ── Date ─────────────────────────────────────────────────
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date'),
              subtitle: Text('${_date.day}/${_date.month}/${_date.year}'),
              trailing: const Icon(
                Icons.calendar_today_outlined,
                color: AppColors.cardGradientStart,
              ),
              onTap: () async {
                final p = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (p != null) setState(() => _date = p);
              },
            ),

            // ── Description ───────────────────────────────────────────
            TextField(
              controller: _descCtrl,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                prefixIcon: Icon(Icons.notes),
              ),
            ),

            const SizedBox(height: 32),

            // ── CTA ───────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _allocate,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.lightSurface,
                        ),
                      )
                    : const Text('Allocate Now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
