import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/savings/data/savings_repository.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/shared/widgets/amount_display.dart';
import 'package:opendur/shared/widgets/confirm_dialog.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';
import 'widgets/goal_progress_card.dart';

final _goalsStreamProvider = StreamProvider<List<SavingsGoalModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value(mockSavingsGoals);
  return SavingsRepository().watchAll();
});

final _savingsRepoProvider = Provider((_) => SavingsRepository());

class SavingsScreen extends ConsumerStatefulWidget {
  const SavingsScreen({super.key});

  @override
  ConsumerState<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends ConsumerState<SavingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ref.read(proactiveServiceProvider).getInsight('savings');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  Widget build(BuildContext context) {
    final goalsAsync = ref.watch(_goalsStreamProvider);

    return Scaffold(
      appBar: const OpenDurAppBar(title: 'Savings Core'),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push(AppRoutes.addGoal),
        child: const Icon(Icons.add),
      ),
      body: goalsAsync.when(
        loading: () => const ShimmerList(),
        error: (e, _) => ErrorState(message: e.toString()),
        data: (goals) {
          final totalCurrent =
              goals.fold<double>(0, (s, g) => s + g.currentAmount);
          final totalTarget =
              goals.fold<double>(0, (s, g) => s + g.targetAmount);
          final overallPct =
              totalTarget > 0 ? totalCurrent / totalTarget : 0.0;

          if (goals.isEmpty) {
            return EmptyState(
              emoji: '🏦',
              title: 'No savings goals',
              subtitle:
                  'Set up goals like an emergency fund, a new laptop, or a holiday trip.',
              actionLabel: 'Add Goal',
              onAction: () => context.push(AppRoutes.addGoal),
            );
          }

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    // ── Summary card ─────────────────────────────────────
                    Container(
                      margin: const EdgeInsets.all(16),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.savingsColor.withValues(alpha: 0.08),
                            AppColors.lightSurface,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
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
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Total saved',
                                        style: AppTextStyles.labelMedium),
                                    const SizedBox(height: 4),
                                    AmountDisplay.large(totalCurrent),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('Overall target',
                                        style: AppTextStyles.labelMedium),
                                    const SizedBox(height: 4),
                                    AmountDisplay.small(totalTarget,
                                        color: AppColors.lightTextSecondary),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: overallPct.clamp(0.0, 1.0),
                              backgroundColor: AppColors.lightBorder,
                              color: AppColors.savingsColor,
                              minHeight: 10,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${(overallPct * 100).round()}% of goal',
                                  style: AppTextStyles.bodySmall),
                              Text(
                                '${CurrencyFormatter.compact(totalTarget - totalCurrent)} remaining',
                                style: AppTextStyles.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Your Goals',
                              style: AppTextStyles.headlineSmall),
                          Text('${goals.length} goal${goals.length == 1 ? '' : 's'}',
                              style: AppTextStyles.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) {
                    final goal = goals[i];
                    return GoalProgressCard(
                      goal: goal,
                      onAddFunds: () => _showAddFundsDialog(context, ref, goal),
                      onEdit: () =>
                          context.push(AppRoutes.addGoal, extra: goal),
                      onDelete: () async {
                        final confirmed = await showConfirmDialog(
                          context: context,
                          title: 'Delete "${goal.name}"?',
                          message:
                              'This will remove the goal and its progress.',
                        );
                        if (confirmed == true) {
                          await ref
                              .read(_savingsRepoProvider)
                              .delete(goal.id);
                        }
                      },
                    );
                  },
                  childCount: goals.length,
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          );
        },
      ),
    );
  }

  void _showAddFundsDialog(
      BuildContext context, WidgetRef ref, SavingsGoalModel goal) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Add funds to ${goal.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Amount (UGX)',
            prefixIcon: Icon(Icons.attach_money),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final amount =
                  double.tryParse(ctrl.text.replaceAll(',', ''));
              if (amount != null && amount > 0) {
                ref.read(_savingsRepoProvider).deposit(goal.id, amount);
                Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
