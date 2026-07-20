import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/features/savings/data/savings_repository.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';

// ── Core repository provider ───────────────────────────────────────────────
final savingsRepositoryProvider = Provider<SavingsRepository>((ref) {
  return SavingsRepository();
});

// ── All goals stream ────────────────────────────────────────────────────────
final goalsStreamProvider = StreamProvider<List<SavingsGoalModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value(mockSavingsGoals);
  return ref.watch(savingsRepositoryProvider).watchAll();
});

// ── Single goal by id ────────────────────────────────────────────────────────
final goalByIdProvider = Provider.family<SavingsGoalModel?, String>((
  ref,
  id,
) {
  final goals = ref.watch(goalsStreamProvider).valueOrNull ?? [];
  try {
    return goals.firstWhere((g) => g.id == id);
  } catch (_) {
    return null;
  }
});
