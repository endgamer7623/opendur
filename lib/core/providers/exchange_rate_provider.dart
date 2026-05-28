import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/services/exchange_rate_service.dart';

/// Live exchange rates: USD, EUR, UGX, JPY cross-rates.
/// Cached for the app session; invalidate to force a refresh.
final exchangeRatesProvider = FutureProvider<Map<String, dynamic>>(
  (_) => ExchangeRateService.fetchRates(),
);
