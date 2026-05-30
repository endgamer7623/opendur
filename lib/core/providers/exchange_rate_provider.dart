import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/services/exchange_rate_service.dart';

/// Live exchange rates with trend fields (usd_ugx_trend, jpy_ugx_trend).
final exchangeRatesProvider = FutureProvider<Map<String, dynamic>>(
  (_) => ExchangeRateService.fetchRates(),
);

/// EUR/USD intraday chart data + bid/ask.
final eurUsdChartProvider = FutureProvider<EurUsdData>(
  (_) => EurUsdChartService.fetch(),
);
