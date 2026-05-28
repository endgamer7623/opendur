import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/features/trading/data/trading_repository.dart';
import 'package:opendur/features/trading/domain/trade_model.dart';

final tradingRepositoryProvider = Provider<TradingRepository>(
  (_) => TradingRepository(),
);

final tradesProvider = FutureProvider.autoDispose<List<TradeModel>>((ref) {
  return ref.watch(tradingRepositoryProvider).listTrades();
});

final tradeStatsProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
  (ref) => ref.watch(tradingRepositoryProvider).getStats(),
);
