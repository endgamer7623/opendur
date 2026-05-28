import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/savings/data/savings_repository.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

final _savingsRepoProvider = Provider((_) => SavingsRepository());

const _emojis = ['🎯', '🏠', '✈️', '💻', '📱', '🚗', '🎓', '💍', '🛡️', '🌱'];

class AddGoalScreen extends ConsumerStatefulWidget {
  final SavingsGoalModel? editGoal;
  const AddGoalScreen({super.key, this.editGoal});

  @override
  ConsumerState<AddGoalScreen> createState() => _AddGoalScreenState();
}

class _AddGoalScreenState extends ConsumerState<AddGoalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _currentCtrl = TextEditingController();

  String _emoji = '🎯';
  DateTime? _deadline;
  int _priority = 1;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.editGoal != null) {
      final g = widget.editGoal!;
      _nameCtrl.text = g.name;
      _targetCtrl.text = g.targetAmount.toStringAsFixed(0);
      _currentCtrl.text = g.currentAmount.toStringAsFixed(0);
      _emoji = g.emoji;
      _deadline = g.deadline;
      _priority = g.priority;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _currentCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(_savingsRepoProvider);
      final goal = SavingsGoalModel(
        id: widget.editGoal?.id ?? const Uuid().v4(),
        name: _nameCtrl.text.trim(),
        targetAmount: double.parse(_targetCtrl.text.replaceAll(',', '')),
        currentAmount:
            double.tryParse(_currentCtrl.text.replaceAll(',', '')) ?? 0,
        emoji: _emoji,
        deadline: _deadline,
        priority: _priority,
        createdAt: widget.editGoal?.createdAt ?? DateTime.now(),
      );
      if (widget.editGoal != null) {
        await repo.update(goal);
      } else {
        await repo.add(goal);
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
    final isEditing = widget.editGoal != null;
    return Scaffold(
      appBar: OpenDurAppBar(title: isEditing ? 'Edit Goal' : 'New Goal'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Emoji picker
            Text('Choose an emoji', style: AppTextStyles.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _emojis
                  .map((e) => GestureDetector(
                        onTap: () => setState(() => _emoji = e),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _emoji == e
                                ? AppColors.savingsColor.withValues(alpha: 0.2)
                                : AppColors.lightSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _emoji == e
                                  ? AppColors.savingsColor
                                  : AppColors.lightBorder,
                            ),
                          ),
                          child: Center(
                              child: Text(e,
                                  style: TextStyle(fontSize: 22.sp))),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 20),

            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                  labelText: 'Goal name', prefixIcon: Icon(Icons.flag_outlined)),
              validator: (v) =>
                  v == null || v.isEmpty ? 'Enter a goal name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _targetCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Target amount (UGX)',
                  prefixIcon: Icon(Icons.attach_money)),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Enter target amount';
                if (double.tryParse(v.replaceAll(',', '')) == null) {
                  return 'Invalid number';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _currentCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Current amount (0 if starting fresh)',
                  prefixIcon: Icon(Icons.savings_outlined)),
            ),
            const SizedBox(height: 14),

            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Deadline (optional)'),
              subtitle: _deadline != null
                  ? Text(
                      '${_deadline!.day}/${_deadline!.month}/${_deadline!.year}')
                  : const Text('No deadline'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_deadline != null)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _deadline = null),
                    ),
                  const Icon(Icons.calendar_today_outlined,
                      color: AppColors.cardGradientStart),
                ],
              ),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _deadline ??
                      DateTime.now().add(const Duration(days: 90)),
                  firstDate: DateTime.now(),
                  lastDate:
                      DateTime.now().add(const Duration(days: 365 * 5)),
                );
                if (picked != null) setState(() => _deadline = picked);
              },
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
                            strokeWidth: 2, color: AppColors.lightBg),
                      )
                    : Text(isEditing ? 'Save Changes' : 'Create Goal'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
