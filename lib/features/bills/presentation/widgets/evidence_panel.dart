import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/services/api_service.dart';

/// Bottom-sheet panel for the DUR Evidence & Reconciliation layer.
///
/// Lets the user:
///   • Connect their Google account and sync financial emails
///     (bank/mobile-money alerts, purchase receipts, subscriptions) —
///     auto-syncs every 5 minutes server-side; this panel also offers a
///     manual sync for an immediate refresh
///   • Review and resolve ambiguous events
class EvidencePanel extends ConsumerStatefulWidget {
  const EvidencePanel({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const EvidencePanel(),
    );
  }

  @override
  ConsumerState<EvidencePanel> createState() => _EvidencePanelState();
}

class _EvidencePanelState extends ConsumerState<EvidencePanel> {
  bool _gmailSyncing = false;
  String? _lastResult;
  List<Map<String, dynamic>> _ambiguous = [];
  bool _loadingAmbiguous = false;

  bool _checkingGmailStatus = true;
  bool _gmailAuthorized = false;
  bool _connectingGmail = false;
  Timer? _gmailPollTimer;

  List<Map<String, dynamic>> _recentEmailEvents = [];
  bool _loadingRecent = false;

  @override
  void initState() {
    super.initState();
    _loadAmbiguous();
    _checkGmailStatus();
    _loadRecentEmailEvents();
  }

  @override
  void dispose() {
    _gmailPollTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkGmailStatus() async {
    try {
      final res = await ApiService.instance.get<Map<String, dynamic>>('/gmail/status');
      final authorized = (res.data ?? {})['authorized'] == true;
      if (mounted) {
        setState(() {
          _gmailAuthorized = authorized;
          _checkingGmailStatus = false;
        });
      }
      if (authorized) {
        _gmailPollTimer?.cancel();
      }
    } catch (_) {
      if (mounted) setState(() => _checkingGmailStatus = false);
    }
  }

  Future<void> _connectGmail() async {
    setState(() => _connectingGmail = true);
    try {
      await ApiService.instance.post<Map<String, dynamic>>('/gmail/connect', data: {});
      // Poll status every 3s for up to 2 minutes while the user approves in-browser.
      var attempts = 0;
      _gmailPollTimer?.cancel();
      _gmailPollTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
        attempts++;
        await _checkGmailStatus();
        if (_gmailAuthorized || attempts >= 40) {
          timer.cancel();
          if (mounted) setState(() => _connectingGmail = false);
          if (_gmailAuthorized) await _loadRecentEmailEvents();
        }
      });
    } catch (e) {
      setState(() => _connectingGmail = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open Google sign-in: $e')),
        );
      }
    }
  }

  Future<void> _loadRecentEmailEvents() async {
    setState(() => _loadingRecent = true);
    try {
      final res = await ApiService.instance.get<Map<String, dynamic>>('/evidence/events');
      final list = (res.data as List?)?.cast<Map<String, dynamic>>() ?? [];
      final emailOnly = list.where((e) => e['channel'] == 'email').take(15).toList();
      if (mounted) setState(() => _recentEmailEvents = emailOnly);
    } catch (_) {
      // non-fatal — panel still usable
    } finally {
      if (mounted) setState(() => _loadingRecent = false);
    }
  }

  Future<void> _loadAmbiguous() async {
    setState(() => _loadingAmbiguous = true);
    try {
      final res = await ApiService.instance
          .get<Map<String, dynamic>>('/evidence/events?event_status=ambiguous');
      final list = (res.data as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (mounted) setState(() => _ambiguous = list);
    } catch (_) {
      // non-fatal — panel still usable
    } finally {
      if (mounted) setState(() => _loadingAmbiguous = false);
    }
  }

  Future<void> _syncGmail() async {
    setState(() { _gmailSyncing = true; _lastResult = null; });
    try {
      final res = await ApiService.instance
          .post<Map<String, dynamic>>('/evidence/sync/email', data: {});
      final data = res.data ?? {};
      final ingested = data['ingested'] ?? 0;
      final matched = data['matched'] ?? 0;
      final err = data['error'];
      if (err != null) {
        setState(() => _lastResult = 'Gmail error: $err');
      } else {
        setState(() => _lastResult = 'Synced: $ingested receipts, $matched matched');
        await _loadAmbiguous();
        await _loadRecentEmailEvents();
      }
    } catch (e) {
      setState(() => _lastResult = 'Sync failed: $e');
    } finally {
      if (mounted) setState(() => _gmailSyncing = false);
    }
  }

  Future<void> _resolve(String eventId, String action, {String? billId}) async {
    try {
      await ApiService.instance.post<dynamic>(
        '/evidence/events/$eventId/resolve',
        data: {'action': action, if (billId != null) 'bill_id': billId},
      );
      await _loadAmbiguous();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Resolve failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: AppColors.lightSurface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.lightBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: AppColors.billsColor, size: 18),
                  const SizedBox(width: 8),
                  Text('Evidence & Reconciliation', style: AppTextStyles.labelLarge),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                children: [
                  // ── Google account connection ───────────────────────────────
                  _SectionHeader('Google Account'),
                  const SizedBox(height: 8),
                  if (_checkingGmailStatus)
                    Row(
                      children: [
                        const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 10),
                        Text('Checking connection…', style: AppTextStyles.labelSmall),
                      ],
                    )
                  else if (_gmailAuthorized)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.positive.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: AppColors.positive, size: 16),
                          const SizedBox(width: 8),
                          Text('Gmail connected', style: AppTextStyles.labelSmall),
                        ],
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      onPressed: _connectingGmail ? null : _connectGmail,
                      icon: _connectingGmail
                          ? const SizedBox(
                              width: 14, height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.mail_outline, size: 16),
                      label: Text(_connectingGmail
                          ? 'Waiting for approval in browser…'
                          : 'Connect Google Account'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.billsColor,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(40),
                      ),
                    ),
                  if (_connectingGmail) ...[
                    const SizedBox(height: 6),
                    Text(
                      'A browser window opened — approve read-only Gmail access, then come back here.',
                      style: AppTextStyles.labelSmall.copyWith(color: AppColors.lightTextSecondary),
                    ),
                  ],

                  // ── Gmail sync ─────────────────────────────────────────────
                  const SizedBox(height: 20),
                  _SectionHeader('Financial Emails'),
                  const SizedBox(height: 8),
                  if (_gmailAuthorized)
                    Text(
                      'Auto-syncs every 5 minutes. Tap to refresh now.',
                      style: AppTextStyles.labelSmall.copyWith(color: AppColors.lightTextSecondary),
                    ),
                  if (_gmailAuthorized) const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: (_gmailSyncing || !_gmailAuthorized) ? null : _syncGmail,
                    icon: _gmailSyncing
                        ? const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync, size: 16),
                    label: Text(_gmailSyncing
                        ? 'Syncing…'
                        : (_gmailAuthorized ? 'Sync now' : 'Connect Google Account first')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.billsColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(40),
                    ),
                  ),

                  // ── Last result banner ─────────────────────────────────────
                  if (_lastResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.positive.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(_lastResult!, style: AppTextStyles.labelSmall),
                    ),
                  ],

                  // ── Ambiguous events ───────────────────────────────────────
                  const SizedBox(height: 20),
                  _SectionHeader('Needs Review (${_ambiguous.length})'),
                  const SizedBox(height: 8),
                  if (_loadingAmbiguous)
                    const Center(child: CircularProgressIndicator()),
                  if (!_loadingAmbiguous && _ambiguous.isEmpty)
                    Text('No ambiguous events — all clear.',
                        style: AppTextStyles.labelSmall.copyWith(
                            color: AppColors.lightTextSecondary)),
                  ..._ambiguous.map((e) => _AmbiguousCard(
                    event: e,
                    onConfirm: () => _resolve(
                      e['dedupe_hash'] as String,
                      'confirm_match',
                      billId: e['matched_bill_id'] as String?,
                    ),
                    onReject: () => _resolve(
                      e['dedupe_hash'] as String,
                      'reject',
                    ),
                    onIgnore: () => _resolve(
                      e['dedupe_hash'] as String,
                      'ignore',
                    ),
                  )),

                  // ── Recent email transactions ───────────────────────────────
                  const SizedBox(height: 20),
                  _SectionHeader('Recent Email Transactions'),
                  const SizedBox(height: 8),
                  if (_loadingRecent)
                    const Center(child: CircularProgressIndicator()),
                  if (!_loadingRecent && _recentEmailEvents.isEmpty)
                    Text(
                      _gmailAuthorized
                          ? 'Nothing synced yet — tap "Sync" above.'
                          : 'Connect your Google account to see detected transactions here.',
                      style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.lightTextSecondary),
                    ),
                  ..._recentEmailEvents.map((e) => _EmailEventTile(event: e)),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) => Text(
        title,
        style: AppTextStyles.labelLarge.copyWith(
          color: AppColors.lightTextSecondary,
          fontSize: 11,
          letterSpacing: 0.8,
        ),
      );
}

String _fmtAmount(double v) {
  if (v >= 1000000) return 'UGX ${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return 'UGX ${(v / 1000).toStringAsFixed(0)}K';
  return 'UGX ${v.toStringAsFixed(0)}';
}

class _EmailEventTile extends StatelessWidget {
  final Map<String, dynamic> event;
  const _EmailEventTile({required this.event});

  @override
  Widget build(BuildContext context) {
    final amount = (event['amount'] as num?)?.toDouble() ?? 0;
    final cp = event['counterparty'] as String? ?? '';
    final direction = event['direction'] as String? ?? 'debit';
    final status = event['status'] as String? ?? 'unmatched';
    final isCredit = direction == 'credit';
    final occurredAt = DateTime.tryParse(event['occurred_at'] as String? ?? '');
    final dateStr = occurredAt != null ? DateFormat('MMM d').format(occurredAt.toLocal()) : '';

    final statusColor = switch (status) {
      'matched' => AppColors.positive,
      'ambiguous' => AppColors.warning,
      'ignored' => AppColors.lightTextMuted,
      _ => AppColors.lightTextSecondary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        children: [
          Icon(
            isCredit ? Icons.arrow_downward : Icons.arrow_upward,
            size: 14,
            color: isCredit ? AppColors.positive : AppColors.negative,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cp.isEmpty ? 'Unknown' : cp, style: AppTextStyles.labelLarge),
                Text('$dateStr · $status',
                    style: AppTextStyles.labelSmall.copyWith(color: statusColor)),
              ],
            ),
          ),
          Text(
            '${isCredit ? '+' : '-'}${_fmtAmount(amount)}',
            style: AppTextStyles.labelLarge.copyWith(
              color: isCredit ? AppColors.positive : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _AmbiguousCard extends StatelessWidget {
  final Map<String, dynamic> event;
  final VoidCallback onConfirm;
  final VoidCallback onReject;
  final VoidCallback onIgnore;

  const _AmbiguousCard({
    required this.event,
    required this.onConfirm,
    required this.onReject,
    required this.onIgnore,
  });

  @override
  Widget build(BuildContext context) {
    final amount = (event['amount'] as num?)?.toDouble() ?? 0;
    final cp = event['counterparty'] as String? ?? '';
    final score = (event['match_score'] as num?)?.toDouble();
    final scoreStr = score != null ? ' (${(score * 100).round()}%)' : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_fmtAmount(amount)} — $cp$scoreStr',
            style: AppTextStyles.labelLarge,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _chip('Confirm', AppColors.positive, onConfirm),
              const SizedBox(width: 8),
              _chip('Reject', AppColors.negative, onReject),
              const SizedBox(width: 8),
              _chip('Ignore', AppColors.lightTextMuted, onIgnore),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(label,
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ),
      );
}
