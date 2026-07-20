import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/providers/exchange_rate_provider.dart';
import 'package:opendur/core/utils/currency_converter.dart';
import 'package:opendur/features/investments/data/live_accounts_repository.dart';
import 'package:opendur/features/investments/domain/live_account_model.dart';

const _pollInterval = Duration(seconds: 30);

final liveAccountsRepositoryProvider = Provider<LiveAccountsRepository>((ref) {
  return LiveAccountsRepository();
});

final liveAccountsStatusProvider = FutureProvider<LiveAccountsStatus>((ref) {
  return ref.watch(liveAccountsRepositoryProvider).getStatus();
});

/// Polls Trading212 every 30s while watched. Yields null on a failed poll
/// (backend unreachable, external API down) rather than throwing — the UI
/// shows a "reconnecting" state and the next poll retries automatically.
final trading212AccountProvider = StreamProvider<Trading212Account?>((
  ref,
) async* {
  final status = await ref.watch(liveAccountsStatusProvider.future);
  if (!status.trading212) return;

  final repo = ref.watch(liveAccountsRepositoryProvider);
  while (true) {
    try {
      yield await repo.getTrading212();
    } catch (_) {
      yield null;
    }
    await Future.delayed(_pollInterval);
  }
});

/// Polls the local Exness MT5 bridge every 30s while watched.
final exnessAccountProvider = StreamProvider<ExnessAccount?>((ref) async* {
  final status = await ref.watch(liveAccountsStatusProvider.future);
  if (!status.exness) return;

  final repo = ref.watch(liveAccountsRepositoryProvider);
  while (true) {
    try {
      yield await repo.getExness();
    } catch (_) {
      yield null;
    }
    await Future.delayed(_pollInterval);
  }
});

// ── UGX conversions (for the portfolio total + pie chart) ────────────────────

/// Trading212's total account value converted to UGX, or null while
/// unconfigured/loading/unreachable.
final trading212UgxProvider = Provider<double?>((ref) {
  final account = ref.watch(trading212AccountProvider).valueOrNull;
  if (account == null) return null;
  final rates = ref.watch(exchangeRatesProvider).valueOrNull;
  return CurrencyConverter.toUgx(account.totalValue, account.currency, rates);
});

/// Exness's equity converted to UGX, or null while
/// unconfigured/loading/unreachable.
final exnessUgxProvider = Provider<double?>((ref) {
  final account = ref.watch(exnessAccountProvider).valueOrNull;
  if (account == null) return null;
  final rates = ref.watch(exchangeRatesProvider).valueOrNull;
  return CurrencyConverter.toUgx(account.equity, account.currency, rates);
});

/// Combined UGX value of every connected live broker account (0 if none
/// are configured or data hasn't loaded yet).
final liveAccountsUgxProvider = Provider<double>((ref) {
  final t212 = ref.watch(trading212UgxProvider) ?? 0;
  final exness = ref.watch(exnessUgxProvider) ?? 0;
  return t212 + exness;
});

// ── "Capital" (cost basis) — value with unrealised P/L backed out, so the
// dashboard's ROI gauge can fold live accounts into the same
// (currentValue - capital) / capital math used for manually-tracked
// investments, without idle cash skewing the percentage. ────────────────────

final trading212CapitalUgxProvider = Provider<double?>((ref) {
  final account = ref.watch(trading212AccountProvider).valueOrNull;
  final valueUgx = ref.watch(trading212UgxProvider);
  if (account == null || valueUgx == null) return null;
  final rates = ref.watch(exchangeRatesProvider).valueOrNull;
  final pnlUgx = CurrencyConverter.toUgx(account.unrealizedPl, account.currency, rates);
  return valueUgx - pnlUgx;
});

final exnessCapitalUgxProvider = Provider<double?>((ref) {
  final account = ref.watch(exnessAccountProvider).valueOrNull;
  final valueUgx = ref.watch(exnessUgxProvider);
  if (account == null || valueUgx == null) return null;
  final rates = ref.watch(exchangeRatesProvider).valueOrNull;
  final pnlUgx = CurrencyConverter.toUgx(account.profit, account.currency, rates);
  return valueUgx - pnlUgx;
});

/// Combined UGX capital (cost basis) of every connected live broker account.
final liveAccountsCapitalUgxProvider = Provider<double>((ref) {
  final t212 = ref.watch(trading212CapitalUgxProvider) ?? 0;
  final exness = ref.watch(exnessCapitalUgxProvider) ?? 0;
  return t212 + exness;
});
