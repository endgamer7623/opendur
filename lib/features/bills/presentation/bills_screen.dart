import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_screen.dart'
    show showNavMenu;
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/bills/presentation/bills_providers.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'widgets/bill_brand.dart';
import 'widgets/bill_tile.dart';
import 'widgets/evidence_panel.dart';

// ── BNPL-style dark palette ──────────────────────────────────────────────────
const _bg = Color(0xFF0B0B0D);
const _accentGreen = Color(0xFF1DB954);

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ref.read(proactiveServiceProvider).getInsight('bills');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  Widget build(BuildContext context) {
    final billsAsync = ref.watch(billsStreamProvider);
    final summary = ref.watch(billsVaultSummaryProvider);
    final user = ref.watch(userProfileProvider).valueOrNull;

    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Fixed top section — header + balance card (top ~60% of the screen).
          Expanded(
            flex: 60,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  displayName: user?.displayName ?? 'there',
                  photoUrl: user?.photoUrl,
                  onAdd: () => context.push(AppRoutes.addBill),
                  onEvidence: () => EvidencePanel.show(context),
                ),
                _BalanceLimitCard(summary: summary),
              ],
            ),
          ),
          // Payments container — sits at ~60%, scrolls internally.
          Expanded(
            flex: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text(
                    'Your payments',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Expanded(
                  child: billsAsync.when(
                    loading: () => const ShimmerList(),
                    error: (e, _) => ErrorState(
                      message: e.toString(),
                      onRetry: () => ref.invalidate(billsStreamProvider),
                    ),
                    data: (bills) {
                      if (bills.isEmpty) {
                        return _EmptyBills(
                          onAction: () => context.push(AppRoutes.addBill),
                        );
                      }
                      final active =
                          bills.where((b) => !b.isPaid).toList()
                            ..sort(
                              (a, b) => a.nextDueDate.compareTo(b.nextDueDate),
                            );
                      final paid = bills.where((b) => b.isPaid).toList()
                        ..sort(
                          (a, b) => b.nextDueDate.compareTo(a.nextDueDate),
                        );
                      return _StackingBills(bills: [...active, ...paid]);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header (avatar + greeting + menu) ─────────────────────────────────────────

class _Header extends StatelessWidget {
  final String displayName;
  final String? photoUrl;
  final VoidCallback onAdd;
  final VoidCallback onEvidence;

  const _Header({
    required this.displayName,
    required this.photoUrl,
    required this.onAdd,
    required this.onEvidence,
  });

  @override
  Widget build(BuildContext context) {
    final firstName = displayName.split(' ').first;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Avatar(photoUrl: photoUrl, displayName: displayName),
                const Spacer(),
                _EvidenceButton(onTap: onEvidence),
                const SizedBox(width: 8),
                _GridMenuButton(onTap: () => showNavMenu(context)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Hi, $firstName!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text('⚡', style: TextStyle(fontSize: 22)),
                const Spacer(),
                GestureDetector(
                  onTap: onAdd,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: _accentGreen,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Four-sector grid button that opens the nav popup (same as the home screen).
class _GridMenuButton extends StatelessWidget {
  final VoidCallback onTap;

  const _GridMenuButton({required this.onTap});

  Widget _tile() => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(2.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B1E),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [_tile(), const SizedBox(width: 3), _tile()],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [_tile(), const SizedBox(width: 3), _tile()],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Opens the Evidence & Reconciliation panel — connect Gmail, sync bank/
// purchase/subscription emails, review matches.
class _EvidenceButton extends StatelessWidget {
  final VoidCallback onTap;

  const _EvidenceButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B1E),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.verified_outlined,
          color: _accentGreen,
          size: 20,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? photoUrl;
  final String displayName;

  const _Avatar({required this.photoUrl, required this.displayName});

  @override
  Widget build(BuildContext context) {
    if (photoUrl != null && photoUrl!.isNotEmpty) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: photoUrl!,
          width: 46,
          height: 46,
          fit: BoxFit.cover,
          placeholder: (_, _) => _fallback(),
          errorWidget: (_, _, _) => _fallback(),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    final letter = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'O';
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFF2A2A2E),
        shape: BoxShape.circle,
      ),
      child: Text(
        letter,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ── Balance limit card ────────────────────────────────────────────────────────

class _BalanceLimitCard extends StatelessWidget {
  final BillsVaultSummary summary;

  const _BalanceLimitCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final total = summary.totalOwed + summary.totalPaid;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        // Frosted translucent sage gradient — same treatment as the home card.
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x597C8270),
            Color.fromARGB(89, 94, 98, 82),
            Color(0x59868C76),
          ],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // Lime highlight glow.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.5, 0.05),
                    radius: 0.9,
                    colors: [Color(0x6BB6E85F), Color(0x00000000)],
                  ),
                ),
              ),
            ),
            // Abstract soft blobs.
            const Positioned(
              left: -46,
              bottom: -34,
              child: _Blob(size: 190, color: Color(0x448FE388)),
            ),
            const Positioned(
              right: -34,
              top: -26,
              child: _Blob(size: 160, color: Color(0x2AFFFFFF)),
            ),
            // Contour texture.
            Positioned.fill(child: CustomPaint(painter: _CardContourPainter())),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
          Row(
            children: [
              Text(
                'Amount still due',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0x1AFFFFFF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            CurrencyFormatter.compact(summary.totalOwed),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'of ${CurrencyFormatter.compact(total)} this cycle',
                style: AppTextStyles.labelSmall.copyWith(color: Colors.white54),
              ),
              const SizedBox(width: 6),
              const Text('💳', style: TextStyle(fontSize: 12)),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: summary.totalCount == 0
                  ? 0
                  : summary.paidCount / summary.totalCount,
              minHeight: 6,
              backgroundColor: const Color(0x22FFFFFF),
              color: _accentGreen,
            ),
          ),
                  const SizedBox(height: 8),
                  Text(
                    '${summary.paidCount} of ${summary.totalCount} bills paid',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: Colors.white38,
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
}

// ── Frosted-card helpers (shared look with the home screen) ──────────────────

class _Blob extends StatelessWidget {
  final double size;
  final Color color;

  const _Blob({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _CardContourPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = Colors.white.withValues(alpha: 0.06);

    final center = Offset(size.width * 0.72, size.height * 0.4);
    for (var i = 1; i <= 8; i++) {
      final r = i * 26.0;
      canvas.drawOval(
        Rect.fromCenter(center: center, width: r * 1.7, height: r * 1.15),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Empty state (dark) ────────────────────────────────────────────────────────

class _EmptyBills extends StatelessWidget {
  final VoidCallback onAction;

  const _EmptyBills({required this.onAction});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🧾', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 20),
            const Text(
              'No bills yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add your recurring bills and OpenDur will always fund them first when income arrives.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: Colors.white54),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: _accentGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('Add First Bill'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sticky-stacking payments container ───────────────────────────────────────

/// Scroll-driven stack: at rest the tabs overlap by [_expandedStep]. As you
/// scroll, each tab locks in place at the top and the tab beneath it slides up
/// and covers it — piling into a deck, one tab at a time.
class _StackingBills extends StatefulWidget {
  final List<BillModel> bills;

  const _StackingBills({required this.bills});

  @override
  State<_StackingBills> createState() => _StackingBillsState();
}

class _StackingBillsState extends State<_StackingBills> {
  // Tab height (25px longer than before).
  static const _cardHeight = 97.0;
  // Spacing between tab tops at rest.
  static const _expandedStep = 68.0;
  // Collapsed sliver shown for each tab once it locks into the top pile.
  static const _peek = 20.0;

  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bills = widget.bills;
    final n = bills.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportH = constraints.maxHeight;
        final bottomPin = math.max(0.0, viewportH - _cardHeight);
        // Scroll just far enough to bring the last tab to the bottom of the
        // viewport. As you scroll, tabs pile up at the top at [_peek]-slivers;
        // the ones still descending keep their [_expandedStep] spacing until
        // they lock. Because spacing only ever shrinks (68 → 20) and never
        // exceeds the tab height (97), consecutive tabs always overlap — the
        // deck stays connected top-to-bottom, no gaps, no bg reveal.
        final maxOffset =
            n >= 2 ? math.max(0.0, (n - 1) * _expandedStep - bottomPin) : 0.0;

        return SingleChildScrollView(
          controller: _controller,
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: viewportH + maxOffset,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final offset = _controller.hasClients
                      ? _controller.offset.clamp(0.0, maxOffset)
                      : 0.0;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = 0; i < n; i++)
                        Positioned(
                          // Every tab descends with the scroll, then locks into
                          // the top pile at an [_peek] sliver. The last tab
                          // lands at the bottom because [maxOffset] caps the
                          // scroll there — no positional override needed, so it
                          // stays overlapped with the tab above it.
                          top: math.max(i * _expandedStep, i * _peek + offset),
                          left: 0,
                          right: 0,
                          height: _cardHeight,
                          child: _BillCardWrapper(
                            bill: bills[i],
                            height: _cardHeight,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Bill card wrapper (handles actions via provider) ─────────────────────────

class _BillCardWrapper extends ConsumerWidget {
  final BillModel bill;
  final double height;

  const _BillCardWrapper({required this.bill, required this.height});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BillCard(
      bill: bill,
      brand: brandFor(bill),
      height: height,
      // Tap → BNPL-style detail screen; long-press → actions (incl. Mark paid).
      onTap: () => context.push('${AppRoutes.bills}/${bill.id}', extra: bill),
      onLongPress: () => _showActions(context, ref),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref) {
    final repo = ref.read(billRepositoryProvider);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1B1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: Colors.white),
                title: const Text('Edit', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.addBill, extra: bill);
                },
              ),
              ListTile(
                leading: Icon(
                  bill.isPaid ? Icons.undo_rounded : Icons.check_rounded,
                  color: Colors.white,
                ),
                title: Text(
                  bill.isPaid ? 'Mark unpaid' : 'Mark paid',
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  if (bill.isPaid) {
                    await repo.markUnpaid(bill.id);
                  } else {
                    await repo.markPaid(bill.id);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Color(0xFFEF5350)),
                title: const Text(
                  'Delete',
                  style: TextStyle(color: Color(0xFFEF5350)),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await repo.delete(bill.id);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}
