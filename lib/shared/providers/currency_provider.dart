import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/shared/providers/user_provider.dart' show currencyProvider;

// Re-export so features only need one import
export 'package:opendur/shared/providers/user_provider.dart' show currencyProvider;

/// Exposes currency-aware formatting helpers throughout the widget tree.
extension CurrencyRef on WidgetRef {
  /// Quick shortcut: ref.format(amount) using current user currency
  String format(double amount, {String? currency}) {
    return CurrencyFormatter.format(amount, currency: currency ?? read(currencyProvider));
  }

  String compact(double amount, {String? currency}) {
    return CurrencyFormatter.compact(amount, currency: currency ?? read(currencyProvider));
  }
}
