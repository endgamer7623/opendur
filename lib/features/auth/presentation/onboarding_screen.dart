import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_strings.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() {
    debugPrint('🚀 [onboarding_screen] createState');
    return _OnboardingScreenState();
  }
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageCtrl = PageController();
  int _currentPage = 0;

  // Slide 2 — income setup
  String _selectedCurrency = 'UGX';
  String _selectedSource = 'salary';

  // Slide 3 — allocation
  int _savingsPct = 20;
  int _investPct = 30;
  int get _billsPct => 100 - _savingsPct - _investPct;

  @override
  void initState() {
    super.initState();
    debugPrint('🚀 === [onboarding_screen] ONBOARDING SCREEN INITIALIZED ===');
  }

  void _next() {
    if (_currentPage < 2) {
      debugPrint(
        '🚀 [onboarding_screen] Next page: from $_currentPage to ${_currentPage + 1}',
      );
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      debugPrint('🚀 [onboarding_screen] Last page, navigating to login');
      _signUpAndContinue();
    }
  }

  Future<void> _signUpAndContinue() async {
    debugPrint('🚀 [onboarding_screen] _signUpAndContinue: Navigating to login');
    // Navigate to login screen where users can sign up or sign in
    context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('🚀 [onboarding_screen] build: currentPage=$_currentPage');
    return Scaffold(
      backgroundColor: AppColors.lightBg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Progress dots ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Row(children: List.generate(3, (i) => _dot(i))),
            ),

            // ── Pages ─────────────────────────────────────────────────────
            Expanded(
              child: PageView(
                controller: _pageCtrl,
                onPageChanged: (p) {
                  debugPrint('🚀 [onboarding_screen] page changed to $p');
                  setState(() => _currentPage = p);
                },
                children: [_slide1, _slide2, _slide3],
              ),
            ),

            // ── Bottom actions ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () {
                      debugPrint(
                        '🚀 [onboarding_screen] Skip pressed, navigating to login',
                      );
                      context.go(AppRoutes.login);
                    },
                    child: const Text(AppStrings.skip),
                  ),
                  ElevatedButton(
                    onPressed: _next,
                    child: Text(
                      _currentPage < 2
                          ? AppStrings.next
                          : AppStrings.getStarted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(int index) {
    final active = index == _currentPage;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(right: 6),
      width: active ? 24 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: active ? AppColors.cardGradientStart : AppColors.lightBorder,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  // ── Slide 1: Three-box intro ────────────────────────────────────────────
  Widget get _slide1 => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(AppStrings.onboarding1Title, style: AppTextStyles.displayMedium),
        const SizedBox(height: 16),
        Text(
          AppStrings.onboarding1Body,
          style: AppTextStyles.bodyLarge.copyWith(
            color: AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 40),

        // Three-box diagram
        ...[
          _boxDiagram(
            '1',
            AppStrings.billsVaultName,
            '🧾',
            AppColors.billsColor,
            'Rent · Utilities · Loans',
          ),
          const SizedBox(height: 12),
          _boxDiagram(
            '2',
            AppStrings.savingsCoreName,
            '🏦',
            AppColors.savingsColor,
            'Emergency fund · Goals',
          ),
          const SizedBox(height: 12),
          _boxDiagram(
            '3',
            AppStrings.investmentWalletName,
            '📈',
            AppColors.investmentsColor,
            'Bonds · Shares · Real Estate',
          ),
        ],
      ],
    ),
  );

  Widget _boxDiagram(
    String number,
    String name,
    String emoji,
    Color color,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Box $number',
                        style: AppTextStyles.labelSmall.copyWith(color: color),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(name, style: AppTextStyles.labelLarge),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Slide 2: Currency & source ──────────────────────────────────────────
  Widget get _slide2 => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(AppStrings.onboarding2Title, style: AppTextStyles.displayMedium),
        const SizedBox(height: 16),
        Text(
          AppStrings.onboarding2Body,
          style: AppTextStyles.bodyLarge.copyWith(
            color: AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 40),

        Text('Base currency', style: AppTextStyles.labelLarge),
        const SizedBox(height: 12),
        _currencySelector(),
        const SizedBox(height: 28),
        Text('Primary income source', style: AppTextStyles.labelLarge),
        const SizedBox(height: 12),
        _sourceSelector(),
      ],
    ),
  );

  Widget _currencySelector() {
    const currencies = ['UGX', 'USD', 'JPY'];
    return Row(
      children: currencies
          .map(
            (c) => Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _selectChip(c, _selectedCurrency == c, () {
                  debugPrint('🚀 [onboarding_screen] Currency selected: $c');
                  setState(() => _selectedCurrency = c);
                }),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _sourceSelector() {
    const sources = {
      'salary': '💼 Salary',
      'freelance': '💻 Freelance',
      'trading': '📈 Trading',
      'other': '💵 Other',
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: sources.entries
          .map(
            (e) => _selectChip(e.value, _selectedSource == e.key, () {
              debugPrint('🚀 [onboarding_screen] Source selected: ${e.key}');
              setState(() => _selectedSource = e.key);
            }),
          )
          .toList(),
    );
  }

  Widget _selectChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.cardGradientStart.withValues(alpha: 0.15)
              : AppColors.lightSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.cardGradientStart : AppColors.lightBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.labelMedium.copyWith(
            color: selected ? AppColors.cardGradientStart : AppColors.lightTextPrimary,
          ),
        ),
      ),
    );
  }

  // ── Slide 3: Allocation split ───────────────────────────────────────────
  Widget get _slide3 => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(AppStrings.onboarding3Title, style: AppTextStyles.displayMedium),
        const SizedBox(height: 16),
        Text(
          AppStrings.onboarding3Body,
          style: AppTextStyles.bodyLarge.copyWith(
            color: AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 40),

        _allocationSlider(
          '🧾 Bills Vault (fixed priority)',
          _billsPct.toDouble(),
          AppColors.billsColor,
          readOnly: true,
        ),
        const SizedBox(height: 20),
        _allocationSlider(
          '🏦 Savings Core',
          _savingsPct.toDouble(),
          AppColors.savingsColor,
          onChanged: (v) {
            debugPrint(
              '🚀 [onboarding_screen] Savings slider changed to ${v.round()}',
            );
            setState(() => _savingsPct = v.round());
          },
        ),
        const SizedBox(height: 20),
        _allocationSlider(
          '📈 Investment Wallet',
          _investPct.toDouble(),
          AppColors.investmentsColor,
          onChanged: (v) {
            debugPrint(
              '🚀 [onboarding_screen] Investment slider changed to ${v.round()}',
            );
            setState(() => _investPct = v.round());
          },
        ),
        const SizedBox(height: 24),

        // Live total bar
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.lightSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _billsPct >= 0 ? AppColors.positive : AppColors.negative,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total'),
              Text(
                '${_savingsPct + _investPct + _billsPct}%',
                style: AppTextStyles.amountSmall.copyWith(
                  color: _billsPct >= 0
                      ? AppColors.positive
                      : AppColors.negative,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _allocationSlider(
    String label,
    double value,
    Color color, {
    ValueChanged<double>? onChanged,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTextStyles.labelMedium),
            Text(
              '${value.round()}%',
              style: AppTextStyles.amountSmall.copyWith(color: color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: color,
            inactiveTrackColor: AppColors.lightBorder,
            thumbColor: readOnly ? color.withValues(alpha: 0.4) : color,
            overlayColor: color.withValues(alpha: 0.15),
          ),
          child: Slider(
            value: value.clamp(0, 100),
            min: 0,
            max: 100,
            divisions: 100,
            onChanged: readOnly ? null : onChanged,
          ),
        ),
      ],
    );
  }
}
