/// Converts any supported currency amount to UGX using live exchange rates.
///
/// Rate map keys: 'usd_to_ugx', 'jpy_to_ugx', 'eur_to_ugx', 'gbp_to_ugx'.
/// Fallback rates are used when live rates are unavailable.
abstract final class CurrencyConverter {
  static const _fallbackRates = {
    'USD': 3700.0,
    'JPY':   25.0,
    'EUR': 4000.0,
    'GBP': 4700.0,
  };

  static double toUgx(
    double amount,
    String currency, [
    Map<String, dynamic>? rates,
  ]) {
    final code = currency.toUpperCase().trim();
    if (code == 'UGX' || code.isEmpty) return amount;

    if (rates != null) {
      final key = '${code.toLowerCase()}_to_ugx';
      final rate = (rates[key] as num?)?.toDouble();
      if (rate != null && rate > 0) return amount * rate;
    }

    final fallback = _fallbackRates[code];
    return fallback != null ? amount * fallback : amount;
  }

  /// Convert a list of (amount, currency) pairs to a single UGX total.
  static double sumToUgx(
    Iterable<(double amount, String currency)> items, [
    Map<String, dynamic>? rates,
  ]) =>
      items.fold(0.0, (sum, item) => sum + toUgx(item.$1, item.$2, rates));
}
