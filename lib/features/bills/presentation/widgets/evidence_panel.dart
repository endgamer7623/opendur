import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/services/api_service.dart';

/// Bottom-sheet panel for the DUR Evidence & Reconciliation layer.
///
/// Lets the user:
///   • Sync Gmail receipts (Spotify + Netflix)
///   • Forward an SMS transaction alert for matching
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
  final _smsController = TextEditingController();
  bool _gmailSyncing = false;
  bool _smsSubmitting = false;
  String? _lastResult;
  List<Map<String, dynamic>> _ambiguous = [];
  bool _loadingAmbiguous = false;

  @override
  void initState() {
    super.initState();
    _loadAmbiguous();
  }

  @override
  void dispose() {
    _smsController.dispose();
    super.dispose();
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
      }
    } catch (e) {
      setState(() => _lastResult = 'Sync failed: $e');
    } finally {
      if (mounted) setState(() => _gmailSyncing = false);
    }
  }

  Future<void> _submitSms() async {
    final body = _smsController.text.trim();
    if (body.isEmpty) return;
    setState(() { _smsSubmitting = true; _lastResult = null; });
    try {
      final res = await ApiService.instance.post<List<dynamic>>(
        '/evidence/ingest',
        data: {'body': body},
      );
      final events = res.data ?? [];
      setState(() {
        _lastResult = events.isEmpty
            ? 'SMS not recognised as a transaction'
            : '${events.length} event(s) ingested';
        _smsController.clear();
      });
      await _loadAmbiguous();
    } catch (e) {
      setState(() => _lastResult = 'Failed: $e');
    } finally {
      if (mounted) setState(() => _smsSubmitting = false);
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
                  // ── Gmail sync ─────────────────────────────────────────────
                  _SectionHeader('Gmail Receipts'),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _gmailSyncing ? null : _syncGmail,
                    icon: _gmailSyncing
                        ? const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync, size: 16),
                    label: Text(_gmailSyncing ? 'Syncing…' : 'Sync Gmail (Spotify + Netflix)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.billsColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(40),
                    ),
                  ),

                  // ── SMS forward ────────────────────────────────────────────
                  const SizedBox(height: 20),
                  _SectionHeader('Forward SMS'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _smsController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Paste an Airtel/dfcu SMS transaction alert…',
                      hintStyle: AppTextStyles.labelSmall,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.lightBorder),
                      ),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _smsSubmitting ? null : _submitSms,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.positive,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(40),
                    ),
                    child: Text(_smsSubmitting ? 'Submitting…' : 'Submit SMS'),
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

  String _fmtAmount(double v) {
    if (v >= 1000000) return 'UGX ${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return 'UGX ${(v / 1000).toStringAsFixed(0)}K';
    return 'UGX ${v.toStringAsFixed(0)}';
  }
}
