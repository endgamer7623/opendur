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

/// BNPL-style bill detail: a branded summary card on top and a synthesized
/// 4-instalment "payments schedule" below. Opened by tapping a bill tab.
///
/// The app models a bill as a single recurring charge, so the instalment plan
/// is derived: [BillModel.amount] split into 4 equal parts across the next 4
/// billing cycles, with the funded portion ([BillModel.allocatedAmount]) shown
/// as already paid.
class BillDetailScreen extends ConsumerWidget {
  final String billId;
  final BillModel? initial;

  const BillDetailScreen({super.key, required this.billId, this.initial});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bills = ref.watch(billsStreamProvider).valueOrNull;
    final bill = _find(bills, billId) ?? initial;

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
                      onPay: () => _pay(context, ref, bill),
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

  Future<void> _pay(BuildContext context, WidgetRef ref, BillModel bill) async {
    if (bill.isPaid) return;
    await ref.read(billRepositoryProvider).markPaid(bill.id);
    if (context.mounted) context.pop();
  }
}

// ── Instalment model + synthesis ─────────────────────────────────────────────

class _Instalment {
  final int index; // 1-based
  final DateTime date;
  final double amount;
  final bool paid;

  const _Instalment({
    required this.index,
    required this.date,
    required this.amount,
    required this.paid,
  });
}

const _kInstalments = 4;

List<_Instalment> _buildSchedule(BillModel bill) {
  final each = bill.amount / _kInstalments;
  final int paidCount;
  if (bill.isPaid) {
    paidCount = _kInstalments;
  } else if (each <= 0) {
    paidCount = 0;
  } else {
    paidCount = (bill.allocatedAmount / each).floor().clamp(0, _kInstalments);
  }

  var date = bill.nextDueDate;
  return [
    for (var i = 0; i < _kInstalments; i++)
      () {
        final inst = _Instalment(
          index: i + 1,
          date: date,
          amount: each,
          paid: i < paidCount,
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
  final VoidCallback onPay;

  const _SchedulePanel({
    required this.bill,
    required this.brand,
    required this.schedule,
    required this.onPay,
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
                    _ScheduleRow(inst: schedule[i], currency: bill.currency),
                    if (i != schedule.length - 1)
                      Divider(
                        color: Colors.white.withValues(alpha: 0.06),
                        height: 1,
                      ),
                  ],
                  const SizedBox(height: 16),
                  _PayNowButton(
                    paid: bill.isPaid,
                    brand: brand,
                    onTap: onPay,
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

  const _ScheduleRow({required this.inst, required this.currency});

  @override
  Widget build(BuildContext context) {
    // Paid rows are dimmed; the pending ones read at full strength.
    final primary =
        Colors.white.withValues(alpha: inst.paid ? 0.42 : 0.92);
    final secondary =
        Colors.white.withValues(alpha: inst.paid ? 0.35 : 0.62);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${inst.index}/$_kInstalments',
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
          _StatusDot(paid: inst.paid),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final bool paid;

  const _StatusDot({required this.paid});

  @override
  Widget build(BuildContext context) {
    if (paid) {
      return Container(
        width: 26,
        height: 26,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check_rounded, size: 16, color: Color(0xFF15150F)),
      );
    }
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.6),
      ),
    );
  }
}

class _PayNowButton extends StatelessWidget {
  final bool paid;
  final BillBrand brand;
  final VoidCallback onTap;

  const _PayNowButton({
    required this.paid,
    required this.brand,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: paid ? null : onTap,
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: paid ? 0.06 : 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    paid
                        ? Icons.check_rounded
                        : Icons.keyboard_double_arrow_right_rounded,
                    color: paid ? const Color(0xFF15150F) : brand.color,
                    size: 22,
                  ),
                ),
              ),
            ),
            Text(
              paid ? 'Paid' : 'Pay now',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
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
