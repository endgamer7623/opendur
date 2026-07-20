import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/investments/presentation/live_accounts_providers.dart';
import 'package:opendur/shared/providers/user_provider.dart';

import 'dashboard_providers.dart';

// ── Palette ───────────────────────────────────────────────────────────────────
const _bg = Color(0xFF121212);
const _barGreen = Color(0xFF7ED957);
const _cardInk = Color(0xFFF2F4EC); // light text on the translucent dark card
const _cardInkSoft = Color(0xB3F2F4EC);

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ref
        .read(proactiveServiceProvider)
        .getInsight('dashboard');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProfileProvider).valueOrNull;
    final name = user?.displayName ?? 'OpenDur';

    final bills = ref.watch(dashboardBillsProvider).valueOrNull ?? [];
    final savings = ref.watch(dashboardSavingsProvider).valueOrNull ?? [];
    final investments =
        ref.watch(dashboardInvestmentsProvider).valueOrNull ?? [];

    // Box 1 — Bills: fraction paid this cycle.
    final billsProgress = bills.isEmpty
        ? 0.0
        : bills.where((b) => b.isPaid).length / bills.length;

    // Box 2 — Savings: total saved vs total target.
    final savTarget = savings.fold<double>(0, (s, g) => s + g.targetAmount);
    final savCurrent = savings.fold<double>(0, (s, g) => s + g.currentAmount);
    final savingsProgress = savTarget > 0
        ? (savCurrent / savTarget).clamp(0.0, 1.0).toDouble()
        : 0.0;

    // Box 3 — Investments: performance mapped -20%..+20% → 0..1.
    // Folds in connected live broker accounts (Trading212/Exness) alongside
    // manually-tracked investments, so ROI reflects the whole portfolio.
    final liveCapital = ref.watch(liveAccountsCapitalUgxProvider);
    final liveValue = ref.watch(liveAccountsUgxProvider);
    final invCapital =
        investments.fold<double>(0, (s, i) => s + i.capitalInvested) +
        liveCapital;
    final invValue =
        investments.fold<double>(0, (s, i) => s + i.computedCurrentValue) +
        liveValue;
    final roi = invCapital > 0
        ? (invValue - invCapital) / invCapital * 100
        : 0.0;
    final investProgress = invCapital > 0
        ? ((roi + 20) / 40).clamp(0.0, 1.0).toDouble()
        : 0.0;

    // Amount in the account = total assets (savings + investments).
    final accountAmount = savCurrent + invValue;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cardHeight = constraints.maxHeight * 0.68;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _BnplCard(
                    name: name,
                    balance: CurrencyFormatter.compact(accountAmount),
                    height: cardHeight,
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Column(
                      children: [
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _BoxMenuItem(
                                      label: 'Savings',
                                      progress: savingsProgress,
                                      onTap: () => context.go(AppRoutes.savings),
                                    ),
                                    _BoxMenuItem(
                                      label: 'Bills',
                                      progress: billsProgress,
                                      onTap: () => context.go(AppRoutes.bills),
                                    ),
                                    _BoxMenuItem(
                                      label: 'Investments',
                                      progress: investProgress,
                                      onTap: () =>
                                          context.go(AppRoutes.investments),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _RecordIncomeBox(
                                  onTap: () =>
                                      context.push(AppRoutes.recordIncome),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Center(
                          child: _GridMenuButton(
                            onTap: () => showNavMenu(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ── "Your money your future" card ────────────────────────────────────────────

class _BnplCard extends StatelessWidget {
  final String name;
  final String balance;
  final double height;

  const _BnplCard({
    required this.name,
    required this.balance,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // 65% transparent (alpha 0x59 ≈ 35% opaque) so the dark background
          // shows through — a frosted translucent card.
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
            // Soft lime glow / highlight blooming from centre-right.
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
            // Abstract soft colour blobs for depth.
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
            const Positioned(
              left: 40,
              top: 120,
              child: _Blob(size: 130, color: Color(0x2263C2FF)),
            ),
            // Abstract line detail (contours, flow curves, particles).
            Positioned.fill(child: CustomPaint(painter: _AbstractPainter())),
            // Bold embossed watermark.
            Positioned(
              left: 22,
              top: 20,
              child: Text(
                'YOUR\nMONEY\nYOUR\nFUTURE',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.12),
                  fontSize: height * 0.128,
                  height: 0.88,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            // "active" status pill.
            Positioned(
              right: 18,
              top: 18,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'active',
                  style: TextStyle(
                    color: Color(0xFF3C6B1C),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            // Chip, brand mark and card details.
            Positioned(
              left: 24,
              right: 24,
              bottom: 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: const [_ChipIcon(), Spacer(), _MastercardMark()],
                  ),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _cardInk,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const Text(
                        '02/24',
                        style: TextStyle(
                          color: _cardInkSoft,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      const Text(
                        '••••',
                        style: TextStyle(
                          color: _cardInkSoft,
                          fontSize: 15,
                          letterSpacing: 3,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        balance,
                        style: const TextStyle(
                          color: _cardInk,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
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

/// A soft radial blob used for abstract depth on the card.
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

/// Abstract background detail: contour clusters, flowing curves, lime accent
/// arcs and scattered particles.
class _AbstractPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // Two concentric contour clusters.
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = Colors.white.withValues(alpha: 0.06);

    final c1 = Offset(w * 0.74, h * 0.40);
    for (var i = 1; i <= 8; i++) {
      final r = i * 24.0;
      canvas.drawOval(
        Rect.fromCenter(center: c1, width: r * 1.7, height: r * 1.15),
        stroke,
      );
    }

    final c2 = Offset(w * 0.16, h * 0.80);
    for (var i = 1; i <= 5; i++) {
      final r = i * 16.0;
      canvas.drawOval(
        Rect.fromCenter(center: c2, width: r * 1.5, height: r * 1.1),
        stroke,
      );
    }

    // Flowing bezier curves across the card.
    final flow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.05);
    for (var i = 0; i < 4; i++) {
      final y = h * (0.2 + i * 0.18);
      final path = Path()..moveTo(-10, y);
      path.cubicTo(
        w * 0.30, y - 30 - i * 4,
        w * 0.60, y + 40 + i * 4,
        w + 10, y - 15,
      );
      canvas.drawPath(path, flow);
    }

    // Lime accent arcs echoing the glow.
    final accent = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0x33B6E85F);
    for (var i = 3; i <= 5; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: c1, radius: i * 24.0),
        -1.2,
        1.8,
        false,
        accent,
      );
    }

    // Scattered particles.
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.12);
    const pts = [
      Offset(0.30, 0.30),
      Offset(0.85, 0.62),
      Offset(0.66, 0.18),
      Offset(0.44, 0.72),
      Offset(0.90, 0.34),
      Offset(0.22, 0.50),
    ];
    for (final p in pts) {
      canvas.drawCircle(Offset(w * p.dx, h * p.dy), 1.6, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// EMV-style chip glyph, drawn with contacts.
class _ChipIcon extends StatelessWidget {
  const _ChipIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 33,
      child: CustomPaint(painter: _ChipPainter()),
    );
  }
}

class _ChipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(7),
    );

    final fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE7E4D2), Color(0xFFAEA98F)],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect, fill);

    final line = Paint()
      ..color = const Color(0x66000000)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), line);
    canvas.drawLine(Offset(w * 0.32, 0), Offset(w * 0.32, h), line);
    canvas.drawLine(Offset(w * 0.68, 0), Offset(w * 0.68, h), line);

    final contact = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w / 2, h / 2),
        width: w * 0.42,
        height: h * 0.52,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(contact, Paint()..color = const Color(0xFFDAD6C0));
    canvas.drawRRect(contact, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Two overlapping frosted circles (Mastercard-style brand mark).
class _MastercardMark extends StatelessWidget {
  const _MastercardMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 36,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 1,
            child: _circle(Colors.white.withValues(alpha: 0.55)),
          ),
          Positioned(
            left: 22,
            top: 1,
            child: _circle(Colors.white.withValues(alpha: 0.38)),
          ),
        ],
      ),
    );
  }

  Widget _circle(Color color) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

// ── Vertical menu item (Savings / Bills / Investments) with green bar ────────

class _BoxMenuItem extends StatelessWidget {
  final String label;
  final double progress;
  final VoidCallback onTap;

  const _BoxMenuItem({
    required this.label,
    required this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progress),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, animatedProgress, _) => LinearProgressIndicator(
                  value: animatedProgress,
                  minHeight: 6,
                  backgroundColor: Colors.white.withValues(alpha: 0.10),
                  color: _barGreen,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Record income box (grey container beside the progress bars) ──────────────

class _RecordIncomeBox extends StatelessWidget {
  final VoidCallback onTap;

  const _RecordIncomeBox({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF26262A),
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.all(14),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: _barGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded, color: Colors.black, size: 26),
              ),
              const SizedBox(height: 12),
              const Text(
                'Record\nincome',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Grid menu button (four-sector square) ────────────────────────────────────

class _GridMenuButton extends StatelessWidget {
  final VoidCallback onTap;

  const _GridMenuButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 54,
        height: 54,
        decoration: const BoxDecoration(
          color: Color(0xFF1E1E1E),
          shape: BoxShape.circle,
        ),
        child: const Center(child: _FourSectorSquare()),
      ),
    );
  }
}

/// A square divided into four sectors (2×2 rounded tiles).
class _FourSectorSquare extends StatelessWidget {
  const _FourSectorSquare();

  Widget _tile() => Container(
    width: 9,
    height: 9,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(2.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [_tile(), const SizedBox(width: 3.5), _tile()],
        ),
        const SizedBox(height: 3.5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [_tile(), const SizedBox(width: 3.5), _tile()],
        ),
      ],
    );
  }
}

// ── Slide-up navigation popup ─────────────────────────────────────────────────

/// Opens the navigation popup, sliding up into the centre of the screen.
void showNavMenu(BuildContext context) {
  showGeneralDialog(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: 'Menu',
    barrierColor: Colors.black.withValues(alpha: 0.5),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => const _NavMenu(),
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: Center(
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.85),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

class _NavItem {
  final String label;
  final IconData icon;
  final String route;
  final Color color;

  const _NavItem(this.label, this.icon, this.route, this.color);
}

class _NavMenu extends StatelessWidget {
  const _NavMenu();

  static const _items = <_NavItem>[
    _NavItem('Home', Icons.home_rounded, AppRoutes.dashboard, Colors.white),
    _NavItem(
      'Bills',
      Icons.credit_card_rounded,
      AppRoutes.bills,
      AppColors.billsColor,
    ),
    _NavItem(
      'Savings',
      Icons.account_balance_wallet_rounded,
      AppRoutes.savings,
      AppColors.savingsColor,
    ),
    _NavItem(
      'Invest',
      Icons.trending_up_rounded,
      AppRoutes.investments,
      AppColors.investmentsColor,
    ),
    _NavItem('Dur AI', Icons.auto_awesome, AppRoutes.dur, _barGreen),
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 300,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1B1E),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 34,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Menu',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [for (final item in _items) _NavTile(item: item)],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final _NavItem item;

  const _NavTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        final router = GoRouter.of(context);
        Navigator.of(context).pop();
        router.go(item.route);
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF2A2A2E),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(item.icon, color: item.color, size: 26),
            const SizedBox(height: 6),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
