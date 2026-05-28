import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/bills/data/bill_repository.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

final _billRepoProvider = Provider((_) => BillRepository());

class AddBillScreen extends ConsumerStatefulWidget {
  final BillModel? editBill;
  const AddBillScreen({super.key, this.editBill});

  @override
  ConsumerState<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends ConsumerState<AddBillScreen> {
  final _formKey = GlobalKey<FormState>();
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

  @override
  void initState() {
    super.initState();
    if (widget.editBill != null) {
      final b = widget.editBill!;
      _nameCtrl.text = b.name;
      _amountCtrl.text = b.amount.toStringAsFixed(0);
      _notesCtrl.text = b.notes;
      _frequency = b.frequency;
      _category = b.category;
      _dueDate = b.nextDueDate;
      _reminderDays = b.reminderDaysBefore;
      _autoPay = b.autoPay;
      _currency = b.currency;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(_billRepoProvider);
      final bill = BillModel(
        id: widget.editBill?.id ?? const Uuid().v4(),
        name: _nameCtrl.text.trim(),
        amount: double.parse(_amountCtrl.text.replaceAll(',', '')),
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
      if (widget.editBill != null) {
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
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.editBill != null;
    return Scaffold(
      appBar: OpenDurAppBar(title: isEditing ? 'Edit Bill' : 'Add Bill'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _field(
              controller: _nameCtrl,
              label: 'Bill name',
              icon: Icons.receipt_long_outlined,
              validator: (v) =>
                  v == null || v.isEmpty ? 'Enter a bill name' : null,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _field(
                    controller: _amountCtrl,
                    label: 'Amount',
                    icon: Icons.attach_money,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Enter amount';
                      if (double.tryParse(v.replaceAll(',', '')) == null) {
                        return 'Invalid number';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 100,
                  child: DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: const InputDecoration(labelText: ''),
                    items: ['UGX', 'USD', 'JPY']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setState(() => _currency = v!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<BillFrequency>(
              initialValue: _frequency,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items: BillFrequency.values
                  .map((f) => DropdownMenuItem(value: f, child: Text(f.label)))
                  .toList(),
              onChanged: (v) => setState(() => _frequency = v!),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<BillCategory>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: BillCategory.values
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text('${c.icon} ${c.label}'),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _category = v!),
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Due Date'),
              subtitle: Text(
                '${_dueDate.day}/${_dueDate.month}/${_dueDate.year}',
                style: AppTextStyles.bodySmall,
              ),
              trailing: const Icon(
                Icons.calendar_today_outlined,
                color: AppColors.cardGradientStart,
              ),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                );
                if (picked != null) setState(() => _dueDate = picked);
              },
            ),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Remind me (days before)',
                  style: AppTextStyles.bodyMedium,
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _reminderDays > 0
                          ? () => setState(() => _reminderDays--)
                          : null,
                    ),
                    Text('$_reminderDays', style: AppTextStyles.amountSmall),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => setState(() => _reminderDays++),
                    ),
                  ],
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-pay', style: AppTextStyles.bodyMedium),
              subtitle: Text(
                'Mark as paid automatically on due date',
                style: AppTextStyles.bodySmall,
              ),
              value: _autoPay,
              onChanged: (v) => setState(() => _autoPay = v),
            ),
            const SizedBox(height: 8),
            _field(
              controller: _notesCtrl,
              label: 'Notes (optional)',
              icon: Icons.notes,
              maxLines: 2,
            ),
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
                          color: AppColors.lightBg,
                        ),
                      )
                    : Text(isEditing ? 'Save Changes' : 'Add Bill'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      validator: validator,
    );
  }
}
