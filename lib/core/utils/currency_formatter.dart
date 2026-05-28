import 'package:intl/intl.dart';

/// Consistent currency formatting across the app.
/// All amounts are displayed with JetBrains Mono (handled by AmountDisplay widget).
abstract final class CurrencyFormatter {
  static final Map<String, NumberFormat> _cache = {};

  static NumberFormat _fmt(String currency) {
    return _cache.putIfAbsent(
      currency,
      () {
        switch (currency.toUpperCase()) {
          case 'UGX':
            return NumberFormat.currency(
              locale: 'en_UG',
              symbol: 'UGX ',
              decimalDigits: 0,
            );
          case 'USD':
            return NumberFormat.currency(
              locale: 'en_US',
              symbol: '\$',
              decimalDigits: 2,
            );
          case 'JPY':
            return NumberFormat.currency(
              locale: 'ja_JP',
              symbol: '¥',
              decimalDigits: 0,
            );
          default:
            return NumberFormat.currency(
              symbol: '$currency ',
              decimalDigits: 2,
            );
        }
      },
    );
  }

  /// Full format: "UGX 1,200,000"
  static String format(double amount, {String currency = 'UGX'}) =>
      _fmt(currency).format(amount);

  /// Compact format: "UGX 1.2M", "UGX 500K", "$2.5M", "¥120,000"
  /// UGX compacts at 1 000+; foreign currencies only compact at 1 000 000+
  /// (foreign amounts in the hundreds are more readable at full precision).
  static String compact(double amount, {String currency = 'UGX'}) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    final isUgx = currency.toUpperCase() == 'UGX';
    final sym = isUgx ? 'UGX ' : _shortSymbol(currency);

    if (abs >= 1000000000) return '$sign$sym${(abs / 1000000000).toStringAsFixed(1)}B';
    if (abs >= 1000000)    return '$sign$sym${(abs / 1000000).toStringAsFixed(1)}M';
    if (abs >= 1000 && isUgx) return '$sign$sym${(abs / 1000).toStringAsFixed(0)}K';
    return format(amount, currency: currency);
  }

  static String _shortSymbol(String currency) {
    switch (currency.toUpperCase()) {
      case 'USD': return '\$';
      case 'JPY': return '¥';
      case 'EUR': return '€';
      case 'GBP': return '£';
      default: return '${currency.toUpperCase()} ';
    }
  }

  /// Plain number with commas, no symbol: "1,200,000"
  static String plain(double amount) =>
      NumberFormat('#,##0', 'en_US').format(amount);

  /// ROI badge: "+12.4%" or "-3.2%"
  static String roi(double pct) {
    final sign = pct >= 0 ? '+' : '';
    return '$sign${pct.toStringAsFixed(1)}%';
  }

  /// Percentage: "24.5%"
  static String percent(double pct) => '${pct.toStringAsFixed(1)}%';
}
