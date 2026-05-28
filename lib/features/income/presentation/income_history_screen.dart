import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/income/data/income_repository.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

final _incomeHistoryProvider = StreamProvider<List<IncomeEntryModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value(mockIncomeEntries);
  return IncomeRepository().watchAll();
});

class IncomeHistoryScreen extends ConsumerWidget {
  const IncomeHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incomeAsync = ref.watch(_incomeHistoryProvider);

    return Scaffold(
      appBar: const OpenDurAppBar(title: 'Income History'),
      body: incomeAsync.when(
        loading: () => const ShimmerList(),
        error: (e, _) => ErrorState(message: e.toString()),
        data: (entries) {
          if (entries.isEmpty) {
            return const EmptyState(
              emoji: '💵',
              title: 'No income recorded yet',
              subtitle: 'Tap "+ Record income" to get started.',
            );
          }
          return ListView.builder(
            itemCount: entries.length,
            itemBuilder: (_, i) {
              final e = entries[i];
              return ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                      child: Text(e.source.icon,
                          style: const TextStyle(fontSize: 18))),
                ),
                title: Text(
                    e.description.isNotEmpty ? e.description : e.source.label,
                    style: AppTextStyles.labelLarge),
                subtitle: Text(AppDateUtils.shortDate(e.date),
                    style: AppTextStyles.bodySmall),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyFormatter.compact(e.amount,
                          currency: e.currency),
                      style: AppTextStyles.amountSmall,
                    ),
                    if (e.isAllocated)
                      Text('Allocated',
                          style: AppTextStyles.labelSmall.copyWith(
                              color:
                                  Theme.of(context).colorScheme.primary)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
