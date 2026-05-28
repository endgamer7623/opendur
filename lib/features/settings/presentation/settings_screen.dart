import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/features/auth/data/auth_repository.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';

final _authRepoProvider = Provider((_) => AuthRepository());

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(userProfileProvider);

    return Scaffold(
      appBar: const OpenDurAppBar(title: 'Settings'),
      body: ListView(
        children: [
          // ── Profile ──────────────────────────────────────────────────
          _sectionHeader('Profile'),
          userAsync.when(
            data: (user) => ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.cardGradientStart.withValues(alpha: 0.2),
                child: Text(
                  user?.displayName.isNotEmpty == true
                      ? user!.displayName[0].toUpperCase()
                      : 'O',
                  style: AppTextStyles.labelLarge
                      .copyWith(color: AppColors.cardGradientStart),
                ),
              ),
              title: Text(user?.displayName ?? '—',
                  style: AppTextStyles.labelLarge),
              subtitle: Text(user?.email ?? '—',
                  style: AppTextStyles.bodySmall),
              trailing: const Icon(Icons.edit_outlined,
                  color: AppColors.lightTextMuted),
            ),
            loading: () => const ListTile(title: Text('Loading...')),
            error: (_, _) => const SizedBox.shrink(),
          ),

          // ── Preferences ──────────────────────────────────────────────
          _sectionHeader('Preferences'),
          _tile(
            icon: Icons.currency_exchange,
            label: 'Currency',
            subtitle: userAsync.valueOrNull?.currency ?? 'UGX',
            onTap: () => _showCurrencyPicker(context),
          ),
          Consumer(
            builder: (context, ref, _) {
              final enabled = ref.watch(proactiveEnabledProvider);
              return SwitchListTile(
                secondary: Icon(
                  Icons.record_voice_over_outlined,
                  color: enabled ? AppColors.cardGradientStart : AppColors.lightTextMuted,
                ),
                title: Text('DUR Proactive Voice', style: AppTextStyles.bodyMedium),
                subtitle: Text(
                  enabled ? 'DUR speaks insights as you navigate' : 'Silent — DUR will not speak unprompted',
                  style: AppTextStyles.bodySmall,
                ),
                value: enabled,
                activeThumbColor: AppColors.cardGradientStart,
                onChanged: (val) {
                  ProactiveService.enabled = val;
                  ref.read(proactiveEnabledProvider.notifier).state = val;
                },
              );
            },
          ),

          // ── Money System ──────────────────────────────────────────────
          _sectionHeader('Money System'),
          _tile(
            icon: Icons.tune,
            label: 'Allocation Rules',
            subtitle: 'Configure how income is split',
            onTap: () => context.push(AppRoutes.allocationRules),
            accentColor: AppColors.cardGradientStart,
          ),
          _tile(
            icon: Icons.pie_chart_outline,
            label: 'Investment Targets',
            subtitle: 'Set target % per asset type',
            onTap: () => context.push(AppRoutes.allocationRules),
          ),

          // ── Notifications ─────────────────────────────────────────────
          _sectionHeader('Notifications'),
          _tile(
            icon: Icons.notifications_outlined,
            label: 'Notifications',
            subtitle: 'Bill reminders, savings milestones',
            onTap: () {},
          ),

          // ── Bank Integration ──────────────────────────────────────────
          _sectionHeader('Integrations'),
          _tile(
            icon: Icons.account_balance_outlined,
            label: 'Bank Integration',
            subtitle: 'Coming soon',
            onTap: () => context.push(AppRoutes.bankLink),
            showChevron: false,
            trailing: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.cardGradientStart.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                    color: AppColors.cardGradientStart.withValues(alpha: 0.3)),
              ),
              child: Text('Soon',
                  style: AppTextStyles.labelSmall
                      .copyWith(color: AppColors.cardGradientStart)),
            ),
          ),

          // ── About ─────────────────────────────────────────────────────
          _sectionHeader('About'),
          _tile(
            icon: Icons.info_outline,
            label: 'About OpenDur',
            subtitle: 'Version 1.0.0',
            onTap: () => _showAboutDialog(context),
          ),

          // ── Sign out ──────────────────────────────────────────────────
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () async {
                await ref.read(_authRepoProvider).signOut();
                if (context.mounted) context.go(AppRoutes.login);
              },
              icon: const Icon(Icons.logout, color: AppColors.negative),
              label: const Text('Sign Out',
                  style: TextStyle(color: AppColors.negative)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.negative),
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(title,
          style: AppTextStyles.labelMedium
              .copyWith(color: AppColors.lightTextSecondary)),
    );
  }

  Widget _tile({
    required IconData icon,
    required String label,
    String? subtitle,
    VoidCallback? onTap,
    Color? accentColor,
    bool showChevron = true,
    Widget? trailing,
  }) {
    return ListTile(
      leading: Icon(icon,
          color: accentColor ?? AppColors.lightTextSecondary),
      title: Text(label, style: AppTextStyles.bodyMedium),
      subtitle: subtitle != null
          ? Text(subtitle, style: AppTextStyles.bodySmall)
          : null,
      trailing: trailing ??
          (showChevron
              ? const Icon(Icons.chevron_right,
                  color: AppColors.lightTextMuted)
              : null),
      onTap: onTap,
    );
  }

  void _showCurrencyPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text('Select Currency', style: AppTextStyles.headlineSmall),
          const SizedBox(height: 8),
          ...['UGX — Ugandan Shilling', 'USD — US Dollar', 'JPY — Japanese Yen']
              .map(
            (c) => ListTile(
              title: Text(c),
              onTap: () => Navigator.pop(context),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'OpenDur',
      applicationVersion: '1.0.0',
      applicationLegalese:
          '© 2025 OpenDur. Your money. Your future. On autopilot.',
    );
  }
}
