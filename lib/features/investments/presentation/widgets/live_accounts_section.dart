import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/investments/domain/live_account_model.dart';
import 'package:opendur/features/investments/presentation/live_accounts_providers.dart';

const _surface = Color(0xFF161719);
const _cardBorder = Color(0x14FFFFFF);
const _accent = AppColors.investmentsColor;

/// "Live accounts" — a read-only reference view of external broker accounts
/// (Trading212, Exness) alongside the manually tracked portfolio. Renders
/// nothing if neither is configured on the backend.
class LiveAccountsSection extends ConsumerWidget {
  const LiveAccountsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(liveAccountsStatusProvider).valueOrNull;
    if (status == null || !status.any) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Live accounts',
                style: AppTextStyles.headlineSmall.copyWith(
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              const _LiveDot(),
            ],
          ),
          const SizedBox(height: 12),
          if (status.trading212) const _Trading212Card(),
          if (status.trading212 && status.exness) const SizedBox(height: 12),
          if (status.exness) const _ExnessCard(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

// ── Pulsing "live" indicator ─────────────────────────────────────────────────

class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1, milliseconds: 200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 1.0).animate(_controller),
      child: Container(
        width: 7,
        height: 7,
        decoration: const BoxDecoration(
          color: AppColors.positive,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

// ── Trading212 card ───────────────────────────────────────────────────────────

class _Trading212Card extends ConsumerWidget {
  const _Trading212Card();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(trading212AccountProvider);
    final account = async.valueOrNull;

    return _BrokerCard(
      badgeLabel: '212',
      badgeColor: const Color(0xFF0F8A5F),
      name: 'Trading212',
      connecting: async.isLoading && account == null,
      unreachable: async.hasValue && account == null,
      updatedAt: account?.updatedAt,
      child: account == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CurrencyFormatter.format(
                    account.totalValue,
                    currency: account.currency,
                  ),
                  style: AppTextStyles.amountLarge.copyWith(color: _accent),
                ),
                const SizedBox(height: 2),
                Text(
                  'Total account value',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: Colors.white38,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _MiniStat(
                      label: 'Cash',
                      value: CurrencyFormatter.compact(
                        account.cashAvailable,
                        currency: account.currency,
                      ),
                    ),
                    _MiniStat(
                      label: 'Invested',
                      value: CurrencyFormatter.compact(
                        account.investedCurrentValue,
                        currency: account.currency,
                      ),
                    ),
                    _MiniStat(
                      label: 'Unrealized P/L',
                      value: CurrencyFormatter.compact(
                        account.unrealizedPl,
                        currency: account.currency,
                      ),
                      valueColor: account.unrealizedPl >= 0
                          ? AppColors.positive
                          : AppColors.negative,
                    ),
                  ],
                ),
                if (account.positions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: _cardBorder),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in account.positions.take(4))
                        _PositionChip(position: p),
                      if (account.positions.length > 4)
                        _MoreChip(count: account.positions.length - 4),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

// ── Exness card ────────────────────────────────────────────────────────────

class _ExnessCard extends ConsumerWidget {
  const _ExnessCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(exnessAccountProvider);
    final account = async.valueOrNull;

    return _BrokerCard(
      badgeLabel: 'MT5',
      badgeColor: const Color(0xFFCE0000),
      name: 'Exness',
      connecting: async.isLoading && account == null,
      unreachable: async.hasValue && account == null,
      updatedAt: account?.updatedAt,
      child: account == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CurrencyFormatter.format(
                    account.equity,
                    currency: account.currency,
                  ),
                  style: AppTextStyles.amountLarge.copyWith(color: _accent),
                ),
                const SizedBox(height: 2),
                Text(
                  'Equity  •  1:${account.leverage}  •  ${account.server ?? ''}',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: Colors.white38,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _MiniStat(
                      label: 'Balance',
                      value: CurrencyFormatter.compact(
                        account.balance,
                        currency: account.currency,
                      ),
                    ),
                    _MiniStat(
                      label: 'Free margin',
                      value: CurrencyFormatter.compact(
                        account.freeMargin,
                        currency: account.currency,
                      ),
                    ),
                    _MiniStat(
                      label: 'Floating P/L',
                      value: CurrencyFormatter.compact(
                        account.profit,
                        currency: account.currency,
                      ),
                      valueColor: account.profit >= 0
                          ? AppColors.positive
                          : AppColors.negative,
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

// ── Shared broker card shell ──────────────────────────────────────────────────

class _BrokerCard extends StatelessWidget {
  final String badgeLabel;
  final Color badgeColor;
  final String name;
  final bool connecting;
  final bool unreachable;
  final DateTime? updatedAt;
  final Widget? child;

  const _BrokerCard({
    required this.badgeLabel,
    required this.badgeColor,
    required this.name,
    required this.connecting,
    required this.unreachable,
    required this.updatedAt,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                name,
                style: AppTextStyles.labelLarge.copyWith(color: Colors.white),
              ),
              const Spacer(),
              Text(
                connecting
                    ? 'Connecting…'
                    : unreachable
                    ? 'Reconnecting…'
                    : _relativeTime(updatedAt),
                style: AppTextStyles.labelXSmall.copyWith(
                  color: unreachable ? AppColors.warning : Colors.white38,
                ),
              ),
            ],
          ),
          if (child != null) ...[const SizedBox(height: 14), child!],
        ],
      ),
    );
  }

  String _relativeTime(DateTime? dt) {
    if (dt == null) return '';
    final secs = DateTime.now().difference(dt).inSeconds;
    if (secs < 5) return 'just now';
    if (secs < 60) return '${secs}s ago';
    return '${(secs / 60).floor()}m ago';
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _MiniStat({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.labelXSmall.copyWith(color: Colors.white38),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTextStyles.labelMedium.copyWith(
              color: valueColor ?? Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _PositionChip extends StatelessWidget {
  final Trading212Position position;

  const _PositionChip({required this.position});

  @override
  Widget build(BuildContext context) {
    final up = position.unrealizedPl >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            position.ticker,
            style: AppTextStyles.labelSmall.copyWith(color: Colors.white70),
          ),
          const SizedBox(width: 6),
          Icon(
            up ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
            size: 14,
            color: up ? AppColors.positive : AppColors.negative,
          ),
        ],
      ),
    );
  }
}

class _MoreChip extends StatelessWidget {
  final int count;

  const _MoreChip({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '+$count more',
        style: AppTextStyles.labelSmall.copyWith(color: Colors.white38),
      ),
    );
  }
}
