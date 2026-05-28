import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_strings.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

class BankLinkScreen extends StatelessWidget {
  const BankLinkScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const OpenDurAppBar(title: 'Bank Integration'),
      body: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.cardGradientStart.withValues(alpha: 0.1),
                shape: BoxShape.circle,
                border: Border.all(
                    color: AppColors.cardGradientStart.withValues(alpha: 0.3)),
              ),
              child: const Icon(Icons.account_balance_outlined,
                  size: 40, color: AppColors.cardGradientStart),
            ),
            const SizedBox(height: 24),
            Text('Coming Soon',
                style: AppTextStyles.displaySmall,
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(
              AppStrings.bankComingSoon,
              style: AppTextStyles.bodyLarge
                  .copyWith(color: AppColors.lightTextSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                _bankChip('MTN Mobile Money', '📱'),
                _bankChip('Airtel Money', '📡'),
                _bankChip('Stanbic Bank', '🏦'),
                _bankChip('Centenary Bank', '🏦'),
                _bankChip('Equity Bank', '🏦'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bankChip(String name, String emoji) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 6),
          Text(name, style: AppTextStyles.labelMedium),
        ],
      ),
    );
  }
}
