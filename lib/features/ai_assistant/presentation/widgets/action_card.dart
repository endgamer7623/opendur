import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/ai_assistant/domain/chat_message_model.dart';

class ActionCard extends StatelessWidget {
  final ChatAction action;

  const ActionCard({super.key, required this.action});

  @override
  Widget build(BuildContext context) {
    final cfg = _config(action.type);
    final reason = action.payload['reason'] as String?
        ?? action.payload['message'] as String?
        ?? action.payload['suggestion'] as String?;

    final extra = _extraLines(action);

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cfg.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cfg.color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(cfg.icon, style: const TextStyle(fontSize: 15)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cfg.label,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: cfg.color,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                if (reason != null && reason.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(reason,
                      style: AppTextStyles.bodySmall
                          .copyWith(color: Colors.white70)),
                ],
                for (final line in extra) ...[
                  const SizedBox(height: 2),
                  Text(line,
                      style: AppTextStyles.bodySmall
                          .copyWith(color: cfg.color.withValues(alpha: 0.75))),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<String> _extraLines(ChatAction a) {
    final lines = <String>[];

    if (a.type == 'refuse_transfer' || a.type == 'warn_spending') {
      final bills = a.payload['unpaid_bills'] as List?;
      if (bills != null && bills.isNotEmpty) {
        lines.add('Unpaid bills: ${bills.join(', ')}');
      }
      final avail = a.payload['available_after_bills'];
      if (avail != null) {
        lines.add('Available after bills: UGX ${_fmt(avail)}');
      }
    }

    if (a.type == 'flag_transaction') {
      final txn = a.payload['transaction'] as String?;
      if (txn != null) lines.add('Transaction: $txn');
    }

    if (a.type == 'suggest') {
      final action = a.payload['action'] as String?;
      if (action != null) lines.add('Recommended: $action');
    }

    if (a.type == 'create_income') {
      final amt = a.payload['amount'];
      final currency = a.payload['currency'] as String? ?? 'UGX';
      final source = a.payload['source'] as String?;
      final desc = a.payload['description'] as String?;
      final date = a.payload['date'] as String?;
      if (amt != null) lines.add('Amount: $currency ${_fmt(amt)}');
      if (source != null) lines.add('Source: $source');
      if (desc != null && desc.isNotEmpty) lines.add('Note: $desc');
      if (date != null) lines.add('Date: $date');
    }

    if (a.type == 'fund_bill') {
      final billName = a.payload['bill_name'] as String?;
      final amt = a.payload['amount'];
      final newAllocated = a.payload['new_allocated'];
      final billTotal = a.payload['bill_total'];
      final isPaid = a.payload['is_now_paid'] as bool? ?? false;
      final note = a.payload['note'] as String?;
      if (billName != null) lines.add('Bill: $billName');
      if (amt != null) lines.add('Funded: UGX ${_fmt(amt)}');
      if (newAllocated != null && billTotal != null) {
        lines.add('Progress: UGX ${_fmt(newAllocated)} / UGX ${_fmt(billTotal)}${isPaid ? ' ✓ Fully funded' : ''}');
      }
      if (note != null && note.isNotEmpty) lines.add(note);
    }

    if (a.type == 'create_bill') {
      final amt = a.payload['amount'];
      if (amt != null) lines.add('Amount: UGX ${_fmt(amt)}');
      final freq = a.payload['frequency'] as String?;
      final due = a.payload['next_due_date'] as String?;
      if (freq != null) lines.add('Frequency: $freq');
      if (due != null) lines.add('Next due: $due');
    }

    if (a.type == 'create_savings_goal') {
      final target = a.payload['target_amount'];
      if (target != null) lines.add('Target: UGX ${_fmt(target)}');
      final priority = a.payload['priority'];
      if (priority != null) lines.add('Priority: $priority');
    }

    if (a.type == 'create_investment') {
      final capital = a.payload['capital_invested'];
      if (capital != null) lines.add('Capital: UGX ${_fmt(capital)}');
      final type = a.payload['asset_type'] as String?;
      if (type != null) lines.add('Type: $type');
    }

    if (a.type == 'deposit_to_savings') {
      final goal = a.payload['goal_name'] as String?;
      final amt = a.payload['amount'];
      if (goal != null) lines.add('Goal: $goal');
      if (amt != null) lines.add('Amount: UGX ${_fmt(amt)}');
    }

    if (a.type == 'update_bill') {
      final billName = a.payload['bill_name'] as String?;
      final updates = a.payload['updates'] as Map?;
      if (billName != null) lines.add('Bill: $billName');
      if (updates != null) {
        for (final entry in updates.entries) {
          lines.add('• ${entry.key}: ${entry.value}');
        }
      }
    }

    if (a.type == 'delete_bill') {
      final deletedName = a.payload['deleted_name'] as String?
          ?? a.payload['bill_name'] as String?;
      final reason = a.payload['reason'] as String?;
      if (deletedName != null) lines.add('Deleted: $deletedName');
      if (reason != null && reason.isNotEmpty) lines.add('Reason: $reason');
    }

    if (a.type == 'allocate') {
      final executed = a.payload['executed'] as bool? ?? false;
      if (!executed) {
        final error = a.payload['error'] as String?;
        lines.add(error != null ? 'Error: $error' : 'Allocation could not be completed.');
        return lines;
      }
      final total = a.payload['total_income'];
      final bills = a.payload['bills_allocated'];
      final savings = a.payload['savings_allocated'];
      final investments = a.payload['investments_allocated'];
      final reserve = a.payload['reserve_added'];
      final unallocated = a.payload['unallocated'];
      final billsCount = a.payload['bills_count'];
      final aiMsg = a.payload['ai_message'] as String?;
      if (total != null) lines.add('Income allocated: UGX ${_fmt(total)}');
      if (bills != null) lines.add('Bills funded: UGX ${_fmt(bills)}${billsCount != null ? ' ($billsCount bill${billsCount == 1 ? '' : 's'})' : ''}');
      if (savings != null) lines.add('Savings topped up: UGX ${_fmt(savings)}');
      if (investments != null && (investments as num) > 0) lines.add('Investments buffered: UGX ${_fmt(investments)}');
      if (reserve != null && (reserve as num) > 0) lines.add('Reserve buffer: UGX ${_fmt(reserve)}');
      if (unallocated != null && (unallocated as num) > 0) lines.add('Unallocated: UGX ${_fmt(unallocated)}');
      if (aiMsg != null && aiMsg.isNotEmpty) lines.add(aiMsg);
      final warnings = a.payload['warnings'] as List?;
      if (warnings != null) {
        for (final w in warnings) {
          lines.add('⚠️ $w');
        }
      }
    }

    return lines;
  }

  String _fmt(dynamic v) {
    final n = v is num ? v.toDouble() : double.tryParse(v.toString()) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(0)}K';
    return n.toStringAsFixed(0);
  }

  _ActionConfig _config(String type) {
    switch (type) {
      case 'refuse_transfer':
        return _ActionConfig(
          color: const Color(0xFFD32F2F),
          icon: '🚫',
          label: 'TRANSFER REFUSED',
        );
      case 'warn_spending':
        return _ActionConfig(
          color: const Color(0xFFF57C00),
          icon: '⚠️',
          label: 'SPENDING WARNING',
        );
      case 'approve_transfer':
        return _ActionConfig(
          color: const Color(0xFF2E7D32),
          icon: '✅',
          label: 'APPROVED',
        );
      case 'suggest':
        return _ActionConfig(
          color: const Color(0xFF1565C0),
          icon: '💡',
          label: 'SUGGESTION',
        );
      case 'flag_transaction':
        return _ActionConfig(
          color: const Color(0xFFE65100),
          icon: '🚩',
          label: 'FLAGGED',
        );
      case 'ask_question':
        return _ActionConfig(
          color: const Color(0xFF6A1B9A),
          icon: '❓',
          label: 'DUR WANTS TO KNOW',
        );
      case 'budget_alert':
        return _ActionConfig(
          color: const Color(0xFFC62828),
          icon: '📉',
          label: 'BUDGET ALERT',
        );
      case 'create_income':
        return _ActionConfig(
          color: const Color(0xFF1B5E20),
          icon: '💵',
          label: 'INCOME RECORDED',
        );
      case 'fund_bill':
        return _ActionConfig(
          color: const Color(0xFF1565C0),
          icon: '🏦',
          label: 'BILL FUNDED',
        );
      case 'create_bill':
        return _ActionConfig(
          color: const Color(0xFF2E7D32),
          icon: '🧾',
          label: 'BILL ADDED',
        );
      case 'create_savings_goal':
        return _ActionConfig(
          color: const Color(0xFF00796B),
          icon: '🏦',
          label: 'SAVINGS GOAL CREATED',
        );
      case 'create_investment':
        return _ActionConfig(
          color: const Color(0xFF1565C0),
          icon: '📈',
          label: 'INVESTMENT LOGGED',
        );
      case 'deposit_to_savings':
        return _ActionConfig(
          color: const Color(0xFF2E7D32),
          icon: '💰',
          label: 'SAVINGS DEPOSIT MADE',
        );
      case 'update_bill':
        return _ActionConfig(
          color: const Color(0xFF1565C0),
          icon: '✏️',
          label: 'BILL UPDATED',
        );
      case 'delete_bill':
        return _ActionConfig(
          color: const Color(0xFFD32F2F),
          icon: '🗑️',
          label: 'BILL DELETED',
        );
      case 'allocate':
        {
          final ok = action.payload['executed'] as bool? ?? false;
          return _ActionConfig(
            color: ok ? const Color(0xFF1B5E20) : const Color(0xFFC62828),
            icon: ok ? '✅' : '❌',
            label: ok ? 'ALLOCATION COMPLETE' : 'ALLOCATION FAILED',
          );
        }
      default:
        return _ActionConfig(
          color: const Color(0xFF546E7A),
          icon: 'ℹ️',
          label: type.toUpperCase().replaceAll('_', ' '),
        );
    }
  }
}

class _ActionConfig {
  final Color color;
  final String icon;
  final String label;
  const _ActionConfig({required this.color, required this.icon, required this.label});
}
