import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';

/// Displays a monetary amount using JetBrains Mono for digit alignment.
class AmountDisplay extends StatelessWidget {
  final double amount;
  final String currency;
  final TextStyle? style;
  final Color? color;
  final bool compact;
  final bool showSign;

  const AmountDisplay({
    super.key,
    required this.amount,
    this.currency = 'UGX',
    this.style,
    this.color,
    this.compact = false,
    this.showSign = false,
  });

  @override
  Widget build(BuildContext context) {
    final formatted = compact
        ? CurrencyFormatter.compact(amount, currency: currency)
        : CurrencyFormatter.format(amount, currency: currency);

    final displayText =
        showSign && amount > 0 ? '+$formatted' : formatted;

    final effectiveColor = color ??
        (showSign
            ? (amount >= 0 ? AppColors.positive : AppColors.negative)
            : null);

    final effectiveStyle =
        (style ?? AppTextStyles.amountMedium).copyWith(color: effectiveColor);

    return Text(displayText, style: effectiveStyle);
  }

  // ── Named constructors for common sizes ──────────────────────────────────

  factory AmountDisplay.large(double amount,
          {String currency = 'UGX', Color? color}) =>
      AmountDisplay(
        amount: amount,
        currency: currency,
        style: AppTextStyles.amountLarge,
        color: color,
      );

  factory AmountDisplay.small(double amount,
          {String currency = 'UGX', Color? color}) =>
      AmountDisplay(
        amount: amount,
        currency: currency,
        style: AppTextStyles.amountSmall,
        color: color,
      );

  factory AmountDisplay.tiny(double amount,
          {String currency = 'UGX', Color? color}) =>
      AmountDisplay(
        amount: amount,
        currency: currency,
        style: AppTextStyles.amountTiny,
        color: color,
      );
}
