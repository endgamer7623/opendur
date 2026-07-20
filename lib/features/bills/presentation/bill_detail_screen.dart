import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/bills/presentation/bills_providers.dart';
import 'widgets/bill_brand.dart';

// Shared dark palette (matches bills_screen).
const _bg = Color(0xFF0B0B0D);

/// BNPL-style bill detail: a branded summary card on top and a "payments
/// schedule" below showing the current bill (paid in full, in one go) plus
/// the next few upcoming full-amount due dates. Opened by tapping a bill tab.
///
/// Flow: tap the circle on the current-cycle row to arm it ("this is the
/// bill I want to pay"), then drag the slider all the way across to confirm.
/// Paying always settles [BillModel.amount] in full; [BillResetService]
/// advances [BillModel.nextDueDate] to the next cycle once it passes.
class BillDetailScreen extends ConsumerStatefulWidget {
  final String billId;
  final BillModel? initial;

  const BillDetailScreen({super.key, required this.billId, this.initial});

  @override
  ConsumerState<BillDetailScreen> createState() => _BillDetailScreenState();
}

class _BillDetailScreenState extends ConsumerState<BillDetailScreen> {
  bool _armed = false;

  @override
  Widget build(BuildContext context) {
    final bills = ref.watch(billsStreamProvider).valueOrNull;
    final bill = _find(bills, widget.billId) ?? widget.initial;

    if (bill == null) {
      // Bill was deleted (or the stream hasn't loaded and nothing was passed).
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(
          child: CircularProgressIndicator(color: Colors.white24),
        ),
      );
    }

    final brand = brandFor(bill);
    final schedule = _buildSchedule(bill);

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BrandCard(bill: bill, brand: brand),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 22, 24, 14),
                      child: Text(
                        'Payments schedule',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _SchedulePanel(
                      bill: bill,
                      brand: brand,
                      schedule: schedule,
                      armed: _armed,
                      onSelectCurrent: bill.isPaid
                          ? null
                          : () => setState(() => _armed = !_armed),
                      onConfirmPay: () => _pay(bill),
                    ),
                  ],
                ),
              ),
            ),
            _CloseButton(onTap: () => context.pop()),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  static BillModel? _find(List<BillModel>? bills, String id) {
    if (bills == null) return null;
    for (final b in bills) {
      if (b.id == id) return b;
    }
    return null;
  }

  Future<void> _pay(BillModel bill) async {
    if (bill.isPaid || !_armed) return;
    await ref.read(billRepositoryProvider).markPaid(bill.id);
    if (mounted) {
      setState(() => _armed = false);
      context.pop();
    }
  }
}

// ── Schedule model + synthesis ───────────────────────────────────────────────

class _Instalment {
  final int index; // 1-based
  final DateTime date;
  final double amount;
  final bool paid;
  final bool current; // true only for the next payable cycle (index 0)

  const _Instalment({
    required this.index,
    required this.date,
    required this.amount,
    required this.paid,
    required this.current,
  });
}

const _kUpcoming = 4;

/// The bill is always paid in full, in one go. This builds the current
/// payable cycle plus a preview of the next few full-amount due dates —
/// there is no partial/instalment state.
List<_Instalment> _buildSchedule(BillModel bill) {
  var date = bill.nextDueDate;
  return [
    for (var i = 0; i < _kUpcoming; i++)
      () {
        final inst = _Instalment(
          index: i + 1,
          date: date,
          amount: bill.amount,
          paid: i == 0 && bill.isPaid,
          current: i == 0,
        );
        date = _advance(date, bill.frequency);
        return inst;
      }(),
  ];
}

DateTime _advance(DateTime d, BillFrequency f) => switch (f) {
  BillFrequency.daily => d.add(const Duration(days: 1)),
  BillFrequency.weekly => d.add(const Duration(days: 7)),
  BillFrequency.biweekly => d.add(const Duration(days: 14)),
  BillFrequency.monthly => DateTime(d.year, d.month + 1, d.day),
  BillFrequency.quarterly => DateTime(d.year, d.month + 3, d.day),
  BillFrequency.annual => DateTime(d.year + 1, d.month, d.day),
  BillFrequency.once => DateTime(d.year, d.month + 1, d.day),
};

// ── Formatting helpers ───────────────────────────────────────────────────────

// "360 AED" — number then currency code, matching the reference design.
String _money(double v, String currency) =>
    '${CurrencyFormatter.plain(v)} $currency';

// "28 JAN 2022"
String _upperDate(DateTime d) => AppDateUtils.shortDate(d).toUpperCase();

// Stable per-bill pseudo order id, e.g. "#3764056154".
String _orderId(String id) {
  final h = id.hashCode.abs();
  return '#${(h % 10000000000).toString().padLeft(10, '0')}';
}

// Stable per-bill card last-4, e.g. "3456".
String _cardLast4(String id) {
  final h = (id.hashCode.abs() ~/ 7) % 10000;
  return h.toString().padLeft(4, '0');
}

Color _shade(Color c, double amount) =>
    Color.alphaBlend(Colors.black.withValues(alpha: amount), c);

// ── Brand summary card ───────────────────────────────────────────────────────

class _BrandCard extends StatelessWidget {
  final BillModel bill;
  final BillBrand brand;

  const _BrandCard({required this.bill, required this.brand});

  @override
  Widget build(BuildContext context) {
    final on = brand.onColor;
    final muted = on.withValues(alpha: 0.72);
    final left = bill.isPaid
        ? 0.0
        : (bill.amount - bill.allocatedAmount).clamp(0.0, bill.amount);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [brand.color, _shade(brand.color, 0.14)],
        ),
        boxShadow: [
          BoxShadow(
            color: brand.color.withValues(alpha: 0.35),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BrandLogo(brand: brand, bill: bill),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: on,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _upperDate(bill.nextDueDate),
                      style: TextStyle(
                        color: muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _money(bill.amount, bill.currency),
                    style: TextStyle(
                      color: on,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    bill.isPaid
                        ? 'Fully paid'
                        : '${_money(left, bill.currency)} left to pay',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          Divider(color: on.withValues(alpha: 0.18), height: 1),
          const SizedBox(height: 16),
          Row(
            children: [
              _MetaColumn(
                label: 'Order ID',
                value: _orderId(bill.id),
                on: on,
                muted: muted,
                align: CrossAxisAlignment.start,
              ),
              const Spacer(),
              _MetaColumn(
                label: bill.paymentMethodHint?.isNotEmpty == true
                    ? bill.paymentMethodHint!
                    : 'Mastercard',
                value: '••••  ${_cardLast4(bill.id)}',
                on: on,
                muted: muted,
                align: CrossAxisAlignment.end,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color on;
  final Color muted;
  final CrossAxisAlignment align;

  const _MetaColumn({
    required this.label,
    required this.value,
    required this.on,
    required this.muted,
    required this.align,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: TextStyle(
            color: muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: on,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _BrandLogo extends StatelessWidget {
  final BillBrand brand;
  final BillModel bill;

  const _BrandLogo({required this.brand, required this.bill});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      alignment: Alignment.center,
      child: brand.asset != null
          ? Padding(
              padding: const EdgeInsets.all(9),
              child: Image.asset(
                brand.asset!,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => _emoji(),
              ),
            )
          : _emoji(),
    );
  }

  Widget _emoji() =>
      Text(bill.category.icon, style: const TextStyle(fontSize: 22));
}

// ── Frosted schedule panel ───────────────────────────────────────────────────

class _SchedulePanel extends StatelessWidget {
  final BillModel bill;
  final BillBrand brand;
  final List<_Instalment> schedule;
  final bool armed;
  final VoidCallback? onSelectCurrent;
  final VoidCallback onConfirmPay;

  const _SchedulePanel({
    required this.bill,
    required this.brand,
    required this.schedule,
    required this.armed,
    required this.onSelectCurrent,
    required this.onConfirmPay,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x14FFFFFF), Color(0x0AFFFFFF)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Stack(
          children: [
            // Soft coloured glow at the bottom — the frosted-glass sheen.
            const Positioned(
              left: -30,
              bottom: -50,
              child: _Glow(size: 190, color: Color(0x3341C463)),
            ),
            const Positioned(
              right: -20,
              bottom: -40,
              child: _Glow(size: 150, color: Color(0x33D9E85F)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < schedule.length; i++) ...[
                    _ScheduleRow(
                      inst: schedule[i],
                      currency: bill.currency,
                      brand: brand,
                      armed: schedule[i].current && armed,
                      onSelect: schedule[i].current ? onSelectCurrent : null,
                    ),
                    if (i != schedule.length - 1)
                      Divider(
                        color: Colors.white.withValues(alpha: 0.06),
                        height: 1,
                      ),
                  ],
                  const SizedBox(height: 16),
                  _SlideToPayButton(
                    paid: bill.isPaid,
                    armed: armed,
                    brand: brand,
                    onConfirm: onConfirmPay,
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

class _ScheduleRow extends StatelessWidget {
  final _Instalment inst;
  final String currency;
  final BillBrand brand;
  final bool armed;
  final VoidCallback? onSelect;

  const _ScheduleRow({
    required this.inst,
    required this.currency,
    required this.brand,
    required this.armed,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    // Future / already-paid rows are dimmed; the actionable row reads full.
    final dim = !inst.current && !inst.paid;
    final primary = Colors.white.withValues(alpha: dim ? 0.5 : 0.92);
    final secondary = Colors.white.withValues(alpha: dim ? 0.4 : 0.62);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              inst.current ? 'DUE' : '+${inst.index - 1}',
              style: TextStyle(
                color: secondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _upperDate(inst.date),
              style: TextStyle(
                color: primary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
          Text(
            _money(inst.amount, currency),
            style: TextStyle(
              color: primary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 16),
          _StatusDot(
            paid: inst.paid,
            selectable: onSelect != null,
            armed: armed,
            brandColor: brand.color,
            onTap: onSelect,
          ),
        ],
      ),
    );
  }
}

/// The select-bill control at the end of each row.
///
/// - Paid → solid white check.
/// - Current & armed → filled in the brand colour ("this is the bill I want
///   to pay").
/// - Current & unarmed → tappable outline ring.
/// - Future rows → plain disabled outline ring (not yet payable).
class _StatusDot extends StatelessWidget {
  final bool paid;
  final bool selectable;
  final bool armed;
  final Color brandColor;
  final VoidCallback? onTap;

  const _StatusDot({
    required this.paid,
    required this.selectable,
    required this.armed,
    required this.brandColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Widget dot;
    if (paid) {
      dot = Container(
        width: 26,
        height: 26,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check_rounded, size: 16, color: Color(0xFF15150F)),
      );
    } else if (armed) {
      dot = Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(color: brandColor, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
      );
    } else {
      dot = Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: selectable ? 0.6 : 0.25),
            width: 1.6,
          ),
        ),
      );
    }

    if (!selectable) return dot;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(padding: const EdgeInsets.all(6), child: dot),
    );
  }
}

/// Drag-to-confirm payment slider. Disabled until the current-cycle row has
/// been armed via its select circle; dragging the thumb to the end pays the
/// bill in full.
class _SlideToPayButton extends StatefulWidget {
  final bool paid;
  final bool armed;
  final BillBrand brand;
  final VoidCallback onConfirm;

  const _SlideToPayButton({
    required this.paid,
    required this.armed,
    required this.brand,
    required this.onConfirm,
  });

  @override
  State<_SlideToPayButton> createState() => _SlideToPayButtonState();
}

class _SlideToPayButtonState extends State<_SlideToPayButton>
    with SingleTickerProviderStateMixin {
  static const _thumbSize = 46.0;
  static const _trackHeight = 58.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  bool _dragging = false;
  bool _confirmed = false;

  @override
  void didUpdateWidget(covariant _SlideToPayButton old) {
    super.didUpdateWidget(old);
    if (!widget.armed && old.armed) {
      _reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _reset() {
    _confirmed = false;
    _controller.animateTo(0, curve: Curves.easeOut);
  }

  void _onDragUpdate(DragUpdateDetails details, double maxDx) {
    if (!widget.armed || widget.paid || _confirmed || maxDx <= 0) return;
    final next = (_controller.value * maxDx + details.delta.dx) / maxDx;
    _controller.value = next.clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.armed || widget.paid || _confirmed) return;
    setState(() => _dragging = false);
    if (_controller.value > 0.82) {
      _confirmed = true;
      _controller.animateTo(1.0, curve: Curves.easeOut).whenComplete(() {
        widget.onConfirm();
      });
    } else {
      _controller.animateTo(0, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final paid = widget.paid;
    final enabled = widget.armed && !paid;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDx = math.max(0.0, constraints.maxWidth - _thumbSize - 12);
        return Container(
          width: double.infinity,
          height: _trackHeight,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: paid ? 0.06 : 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final dx = paid ? maxDx : _controller.value * maxDx;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    paid
                        ? 'Paid'
                        : (widget.armed ? 'Slide to pay' : 'Select bill above'),
                    style: TextStyle(
                      color: Colors.white.withValues(
                        alpha: enabled || paid ? 1 : 0.5,
                      ),
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Positioned(
                    left: 6 + dx,
                    child: GestureDetector(
                      onHorizontalDragStart: enabled
                          ? (_) => setState(() => _dragging = true)
                          : null,
                      onHorizontalDragUpdate: enabled
                          ? (d) => _onDragUpdate(d, maxDx)
                          : null,
                      onHorizontalDragEnd: enabled ? _onDragEnd : null,
                      child: Container(
                        width: _thumbSize,
                        height: _thumbSize,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(
                            alpha: enabled || paid ? 1 : 0.5,
                          ),
                          shape: BoxShape.circle,
                          boxShadow: _dragging
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(
                          paid
                              ? Icons.check_rounded
                              : Icons.keyboard_double_arrow_right_rounded,
                          color: paid ? const Color(0xFF15150F) : widget.brand.color,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;

  const _Glow({required this.size, required this.color});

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

// ── Close button ─────────────────────────────────────────────────────────────

class _CloseButton extends StatelessWidget {
  final VoidCallback onTap;

  const _CloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B1E),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.close_rounded, color: Colors.white70, size: 24),
      ),
    );
  }
}
