import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_strings.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/providers/exchange_rate_provider.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/ai_assistant/data/bank_statement_parser.dart';
import 'package:opendur/features/ai_assistant/data/chat_repository.dart';
import 'package:opendur/features/ai_assistant/data/pdf_bank_statement_parser.dart';
import 'package:opendur/features/trading/data/trading_repository.dart';
import 'package:opendur/features/ai_assistant/domain/bank_transaction_model.dart';
import 'package:opendur/features/ai_assistant/domain/chat_message_model.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/bills/presentation/bills_providers.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_providers.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/investment_providers.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'widgets/dur_avatar.dart';
import 'widgets/message_bubble.dart';
import 'widgets/typing_indicator.dart';

// ── Bank transactions (session-only CSV state) ─────────────────────────────

class _BankTxnsNotifier extends StateNotifier<List<BankTransactionModel>> {
  _BankTxnsNotifier() : super(const []);
  void set(List<BankTransactionModel> txns) => state = txns;
  void clear() => state = const [];
}

final _bankTxnsProvider =
    StateNotifierProvider<_BankTxnsNotifier, List<BankTransactionModel>>(
  (_) => _BankTxnsNotifier(),
);

// ── Financial context provider ──────────────────────────────────────────────
// Reactively combines all live streams into the JSON payload Dur receives
// on every message.  The backend uses this as the accountant's source-of-truth.

final _durContextProvider = Provider<Map<String, dynamic>>((ref) {
  final bills = ref.watch(billsStreamProvider).valueOrNull ?? [];
  final savings = ref.watch(dashboardSavingsProvider).valueOrNull ?? [];
  final investments = ref.watch(investmentsStreamProvider).valueOrNull ?? [];
  final incomeList = ref.watch(lastIncomeProvider).valueOrNull ?? [];
  final txns = ref.watch(_bankTxnsProvider);
  final rates = ref.watch(exchangeRatesProvider).valueOrNull;

  return _buildFinancialContext(
    bills: bills,
    savings: savings,
    investments: investments,
    lastIncome: incomeList.isEmpty ? null : incomeList.first,
    transactions: txns,
    exchangeRates: rates,
  );
});

Map<String, dynamic> _buildFinancialContext({
  required List<BillModel> bills,
  required List<SavingsGoalModel> savings,
  required List<InvestmentModel> investments,
  required IncomeEntryModel? lastIncome,
  required List<BankTransactionModel> transactions,
  Map<String, dynamic>? exchangeRates,
}) {
  // Bills
  final overdue = bills.where((b) => b.isOverdue).toList();
  final dueThisWeek = bills.where((b) => b.isDueThisWeek && !b.isPaid).toList();
  final totalDue =
      bills.where((b) => !b.isPaid).fold(0.0, (s, b) => s + b.amount);
  final totalOverdue = overdue.fold(0.0, (s, b) => s + b.amount);

  // Savings
  final totalSaved = savings.fold(0.0, (s, g) => s + g.currentAmount);
  final totalTarget = savings.fold(0.0, (s, g) => s + g.targetAmount);

  // Investments
  final totalCapital =
      investments.fold(0.0, (s, i) => s + i.capitalInvested);
  final totalValue =
      investments.fold(0.0, (s, i) => s + i.computedCurrentValue);

  // Bank statement
  Map<String, dynamic>? statementCtx;
  if (transactions.isNotEmpty) {
    final spending = <String, double>{};
    var credits = 0.0;
    var debits = 0.0;

    for (final t in transactions) {
      if (t.isCredit) {
        credits += t.amount;
      } else {
        debits += t.amount.abs();
        spending[t.category] =
            (spending[t.category] ?? 0) + t.amount.abs();
      }
    }

    final topExpenses = (transactions.where((t) => t.isDebit).toList()
          ..sort((a, b) => a.amount.compareTo(b.amount))) // most negative first
        .take(5)
        .map((t) => t.toJson())
        .toList();

    final sorted = transactions;
    final from = sorted.last.date;
    final to = sorted.first.date;

    statementCtx = {
      'transaction_count': transactions.length,
      'period_from': '${from.year}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}',
      'period_to': '${to.year}-${to.month.toString().padLeft(2, '0')}-${to.day.toString().padLeft(2, '0')}',
      'total_credits_ugx': credits,
      'total_debits_ugx': debits,
      'net_flow_ugx': credits - debits,
      'spending_by_category': spending,
      'top_5_expenses': topExpenses,
    };
  }

  return {
    'as_of': () {
      final now = DateTime.now();
      return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    }(),
    'bills': {
      'total_due_ugx': totalDue,
      'total_overdue_ugx': totalOverdue,
      'overdue_count': overdue.length,
      'due_this_week': dueThisWeek
          .map((b) => {
                'name': b.name,
                'amount': b.amount,
                'days_until_due': b.daysUntilDue,
                'is_overdue': b.isOverdue,
                'category': b.category.label,
              })
          .toList(),
      'all': bills
          .map((b) => {
                'name': b.name,
                'amount': b.amount,
                'is_paid': b.isPaid,
                'days_until_due': b.daysUntilDue,
                'category': b.category.label,
              })
          .toList(),
    },
    'savings': {
      'total_saved_ugx': totalSaved,
      'total_target_ugx': totalTarget,
      'overall_progress_pct':
          totalTarget > 0 ? (totalSaved / totalTarget * 100).round() : 0,
      'goals': savings
          .map((g) => {
                'name': g.name,
                'target': g.targetAmount,
                'saved': g.currentAmount,
                'progress_pct': (g.progressPct * 100).round(),
                'remaining': g.remaining,
                'is_on_track': g.isOnTrack,
              })
          .toList(),
    },
    'investments': {
      'total_capital_ugx': totalCapital,
      'total_current_value_ugx': totalValue,
      'total_gain_ugx': totalValue - totalCapital,
      'roi_pct': totalCapital > 0
          ? ((totalValue - totalCapital) / totalCapital * 100)
          : 0,
      'active_count': investments.length,
      'holdings': investments
          .map((i) => {
                'name': i.name,
                'type': i.assetType.label,
                'capital': i.capitalInvested,
                'current_value': i.computedCurrentValue,
                'roi_pct': i.roiPct,
                if (i.daysUntilMaturity != null)
                  'days_until_maturity': i.daysUntilMaturity,
              })
          .toList(),
    },
    if (lastIncome != null)
      'last_income': {
        'amount': lastIncome.amount,
        'source': lastIncome.source.label,
        'date':
            '${lastIncome.date.year}-${lastIncome.date.month.toString().padLeft(2, '0')}-${lastIncome.date.day.toString().padLeft(2, '0')}',
      },
    if (statementCtx != null) 'bank_statement': statementCtx,
    if (exchangeRates != null) 'exchange_rates': exchangeRates,
    // Phase 3 will populate evidence reconciliation data from the evidence router
    'reconciliation': null,
  };
}

// ── Chat state ──────────────────────────────────────────────────────────────

final _chatRepoProvider = Provider((_) => ChatRepository());

final _messagesProvider =
    StateNotifierProvider<_MessagesNotifier, List<ChatMessageModel>>(
  (ref) => _MessagesNotifier(),
);

class _MessagesNotifier extends StateNotifier<List<ChatMessageModel>> {
  _MessagesNotifier() : super(_initialGreeting());

  static List<ChatMessageModel> _initialGreeting() => [
        ChatMessageModel(
          id: 'dur_welcome',
          role: ChatRole.assistant,
          content:
              "I'm Dur, your personal accountant.\n\n"
              "I have access to your bills, savings, and investments. "
              "Upload a CSV bank statement and I'll analyze your spending, "
              "flag concerns, and tell you exactly whether you can afford "
              "anything you're considering.",
          timestamp: DateTime.now(),
        ),
      ];

  void add(ChatMessageModel msg) => state = [...state, msg];

  void replaceTyping(ChatMessageModel msg) =>
      state = state.map((m) => m.id == '__typing__' ? msg : m).toList();

  void addTyping() => state = [
        ...state,
        ChatMessageModel(
          id: '__typing__',
          role: ChatRole.assistant,
          content: '…',
          timestamp: DateTime.now(),
        ),
      ];
}

// ── Quick prompts ───────────────────────────────────────────────────────────

const _quickPrompts = [
  AppStrings.quickPrompt1,
  AppStrings.quickPrompt2,
  AppStrings.quickPrompt3,
  AppStrings.quickPrompt4,
  AppStrings.quickPrompt5,
];

// ── Screen ──────────────────────────────────────────────────────────────────

class DurChatScreen extends ConsumerStatefulWidget {
  const DurChatScreen({super.key});

  @override
  ConsumerState<DurChatScreen> createState() => _DurChatScreenState();
}

class _DurChatScreenState extends ConsumerState<DurChatScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _isTyping = false;

  // ── Voice state ────────────────────────────────────────────────────────────
  final _voice = VoiceService.instance;
  bool _voiceMode = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  String _liveTranscript = '';

  @override
  void initState() {
    super.initState();
    _voice.initTts();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ProactiveService().getInsight('ai_assistant');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  void dispose() {
    _voice.stopSpeaking();
    _voice.stopListening();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── Statement upload (CSV or PDF) ──────────────────────────────────────────

  // Trading CSV headers: any of these in the first row → route to trading analysis.
  static const _tradingHeaders = [
    'ticket', 'open time', 'close time', 'open price', 'close price',
    'profit', 'symbol', 'deal', 'order', 'entry', 'direction',
    's/l', 't/p', 'swap', 'commission', 'volume', 'size',
  ];

  static bool _isTradingCsv(String firstLine) {
    final lower = firstLine.toLowerCase();
    final matches = _tradingHeaders.where((h) => lower.contains(h)).length;
    return matches >= 3;
  }

  Future<void> _uploadStatement() async {
    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt', 'pdf'],
        withData: true,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open file picker.')),
        );
      }
      return;
    }

    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    final ext = (file.extension ?? '').toLowerCase();
    final isPdf = ext == 'pdf';

    // For CSVs: peek at the first line to detect trading exports.
    if (!isPdf) {
      String content;
      try {
        if (file.path != null) {
          content = await File(file.path!).readAsString();
        } else if (file.bytes != null) {
          content = String.fromCharCodes(file.bytes!);
        } else {
          throw Exception('no bytes');
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to read the CSV file.')),
          );
        }
        return;
      }

      final firstLine = content.split('\n').first;
      if (_isTradingCsv(firstLine)) {
        await _uploadTradingCsv(file);
        return;
      }

      // Bank statement flow (existing)
      List<BankTransactionModel> txns;
      try {
        txns = BankStatementParser.parse(content);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to parse CSV bank statement.')),
          );
        }
        return;
      }
      if (txns.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No transactions found. Make sure the file is a valid bank statement.'),
            ),
          );
        }
        return;
      }
      await _finishBankStatementUpload(txns, 'CSV');
      return;
    }

    // PDF flow (unchanged)
    List<BankTransactionModel> txns = [];
    try {
      Uint8List? bytes;
      if (file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      } else if (file.bytes != null) {
        bytes = file.bytes!;
      }
      if (bytes == null) throw Exception('no bytes');
      txns = PdfBankStatementParser.parse(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to read the PDF file.')),
        );
      }
      return;
    }
    if (txns.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No transactions found. Make sure the file is a valid bank statement.'),
          ),
        );
      }
      return;
    }
    await _finishBankStatementUpload(txns, 'PDF');
  }

  Future<void> _finishBankStatementUpload(List<BankTransactionModel> txns, String fileType) async {
    ref.read(_bankTxnsProvider.notifier).set(txns);
    final credits = txns.where((t) => t.isCredit).fold(0.0, (s, t) => s + t.amount);
    final debits  = txns.where((t) => t.isDebit).fold(0.0, (s, t) => s + t.amount.abs());
    final from    = txns.last.date;
    final to      = txns.first.date;
    final fromStr = '${from.day} ${_monthName(from.month)} ${from.year}';
    final toStr   = '${to.day} ${_monthName(to.month)} ${to.year}';
    await _sendMessage(
      'I just uploaded my bank statement ($fileType, $fromStr – $toStr, '
      '${txns.length} transactions). '
      'Total received: UGX ${CurrencyFormatter.compact(credits)}, '
      'Total spent: UGX ${CurrencyFormatter.compact(debits)}. '
      'Please analyze my spending patterns, flag any concerns, '
      'and tell me how my cash flow looks against my bills and goals.',
    );
  }

  Future<void> _uploadTradingCsv(PlatformFile file) async {
    if (file.path == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot access trading CSV file path.')),
        );
      }
      return;
    }

    setState(() => _isTyping = true);
    ref.read(_messagesProvider.notifier).addTyping();
    _scrollToBottom();

    try {
      final result = await TradingRepository().analyzeCSV(file.path!);

      if (!mounted) return;

      final replyMsg = ChatMessageModel(
        id: const Uuid().v4(),
        role: ChatRole.assistant,
        content: result.reply,
        timestamp: DateTime.now(),
      );
      ref.read(_messagesProvider.notifier).replaceTyping(replyMsg);
      _scrollToBottom();

      if (result.reply.isNotEmpty) _voice.speak(result.reply);

      // Notify about investment creation/update
      if (result.investmentAction == 'created' || result.investmentAction == 'updated') {
        final pnlStr = result.netPnl >= 0
            ? '+\$${result.netPnl.toStringAsFixed(2)}'
            : '-\$${result.netPnl.abs().toStringAsFixed(2)}';
        final msg = result.investmentAction == 'created'
            ? '💱 Trading investment created ($pnlStr net P&L). View it in the Investments tab.'
            : '💱 Trading investment updated ($pnlStr added). Check your portfolio.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            duration: const Duration(seconds: 5),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to analyze trading CSV: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isTyping = false);
    }
  }

  // ── Voice mode ─────────────────────────────────────────────────────────────

  Future<void> _toggleVoiceMode() async {
    if (_voiceMode) {
      await _voice.stopSpeaking();
      await _voice.stopListening();
      setState(() {
        _voiceMode = false;
        _isListening = false;
        _isSpeaking = false;
        _liveTranscript = '';
      });
    } else {
      setState(() => _voiceMode = true);
    }
  }

  Future<void> _toggleMic() async {
    if (_isTyping) return;

    if (_isListening) {
      // User tapped mic while listening — stop and put transcript in field
      await _voice.stopListening();
      setState(() {
        _isListening = false;
        if (_liveTranscript.trim().isNotEmpty) {
          _inputCtrl.text = _liveTranscript.trim();
          _liveTranscript = '';
        }
      });
      return;
    }

    // Stop any ongoing TTS, then start listening
    await _voice.stopSpeaking();
    setState(() {
      _isSpeaking = false;
      _isListening = true;
      _liveTranscript = '';
    });

    final ok = await _voice.listen(
      onResult: (text, isFinal) {
        if (!mounted) return;
        setState(() => _liveTranscript = text);
        if (isFinal && text.trim().isNotEmpty) {
          setState(() {
            _isListening = false;
            _liveTranscript = '';
          });
          _sendMessage(text.trim());
        }
      },
    );

    if (!ok && mounted) {
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Microphone unavailable. '
            'Check Windows Settings → Privacy → Microphone.',
          ),
        ),
      );
    }
  }

  // ── Send message ───────────────────────────────────────────────────────────

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    _inputCtrl.clear();

    // Stop any in-flight voice activity before sending
    if (_isListening) {
      await _voice.stopListening();
      setState(() { _isListening = false; _liveTranscript = ''; });
    }
    if (_isSpeaking) {
      await _voice.stopSpeaking();
      setState(() => _isSpeaking = false);
    }

    final userMsg = ChatMessageModel(
      id: const Uuid().v4(),
      role: ChatRole.user,
      content: text.trim(),
      timestamp: DateTime.now(),
    );

    ref.read(_messagesProvider.notifier).add(userMsg);
    setState(() => _isTyping = true);
    ref.read(_messagesProvider.notifier).addTyping();
    _scrollToBottom();

    // Snapshot the financial context at send time (already reactive via provider)
    final context = ref.read(_durContextProvider);

    try {
      final history = ref
          .read(_messagesProvider)
          .where((m) => m.id != '__typing__')
          .toList();

      final result = await ref.read(_chatRepoProvider).sendMessage(
            message: text.trim(),
            history: history,
            financialContext: context,
          );

      // Strip ```json ... ``` action blocks — they are rendered as ActionCards,
      // not as raw markdown in the bubble.
      final cleanReply = result.reply
          .replaceAll(
            RegExp(r'```(?:json)?\s*\{[^`]*\}\s*```', dotAll: true),
            '',
          )
          .trim();

      final replyMsg = ChatMessageModel(
        id: const Uuid().v4(),
        role: ChatRole.assistant,
        content: cleanReply,
        timestamp: DateTime.now(),
        actions: result.actions,
      );

      ref.read(_messagesProvider.notifier).replaceTyping(replyMsg);

      // Auto-speak in voice mode (don't await — TTS plays in background)
      if (_voiceMode && mounted) {
        setState(() => _isSpeaking = true);
        _voice.speak(cleanReply, onComplete: () {
          if (!mounted) return;
          setState(() => _isSpeaking = false);
          if (_voiceMode && !_isListening && !_isTyping) _toggleMic();
        });
      }
    } catch (_) {
      ref.read(_messagesProvider.notifier).replaceTyping(
            ChatMessageModel(
              id: const Uuid().v4(),
              role: ChatRole.assistant,
              content:
                  'I can\'t reach the backend right now. Make sure the API server is running.',
              timestamp: DateTime.now(),
            ),
          );
    } finally {
      setState(() => _isTyping = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _monthName(int m) => const [
        '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ][m];

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(_messagesProvider);
    final txns = ref.watch(_bankTxnsProvider);
    final hasStatement = txns.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: AppColors.lightBg,
        title: Row(
          children: [
            const DurAvatar(size: 32),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppStrings.assistantName,
                    style: AppTextStyles.headlineSmall),
                Text(
                  hasStatement
                      ? '${txns.length} transactions loaded'
                      : 'Personal AI Accountant',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: hasStatement
                        ? AppColors.cardGradientStart
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (hasStatement)
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: 'Clear bank statement',
              onPressed: () =>
                  ref.read(_bankTxnsProvider.notifier).clear(),
            ),
          IconButton(
            icon: Icon(
              _voiceMode
                  ? Icons.headset_mic
                  : Icons.headset_mic_outlined,
              color: _voiceMode
                  ? AppColors.cardGradientStart
                  : null,
            ),
            tooltip: _voiceMode ? 'Exit voice mode' : 'Voice mode',
            onPressed: _toggleVoiceMode,
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Bank statement summary banner ───────────────────────────
          if (hasStatement) _StatementBanner(txns: txns),

          // ── Messages ────────────────────────────────────────────────
          Expanded(
            child: messages.length == 1
                ? _QuickPromptsView(
                    onPrompt: _sendMessage,
                    messages: messages,
                    onUpload: _uploadStatement,
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: messages.length,
                    itemBuilder: (_, i) {
                      final msg = messages[i];
                      if (msg.id == '__typing__') {
                        return Padding(
                          padding:
                              const EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Row(
                            children: [
                              const DurAvatar(size: 30),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.lightSurface,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(16),
                                    topRight: Radius.circular(16),
                                    bottomRight: Radius.circular(16),
                                    bottomLeft: Radius.circular(4),
                                  ),
                                  border: Border.all(
                                      color: AppColors.lightBorder),
                                ),
                                child: const TypingIndicator(),
                              ),
                            ],
                          ),
                        );
                      }
                      return MessageBubble(message: msg);
                    },
                  ),
          ),

          // ── Quick prompts strip ──────────────────────────────────────
          if (messages.length > 1)
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: _quickPrompts.map((p) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => _sendMessage(p),
                      child: Chip(
                        label: Text(p,
                            style: AppTextStyles.labelSmall,
                            maxLines: 1),
                        backgroundColor: AppColors.lightSurface,
                        side: const BorderSide(
                            color: AppColors.lightBorder),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

          // ── Listening banner ─────────────────────────────────────────
          if (_isListening)
            _ListeningBanner(transcript: _liveTranscript),

          // ── Input bar ────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 16),
            decoration: BoxDecoration(
              color: AppColors.lightSurface,
              border: const Border(
                  top: BorderSide(color: AppColors.lightBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  // Upload button
                  IconButton(
                    icon: Icon(
                      hasStatement
                          ? Icons.attach_file
                          : Icons.upload_file_outlined,
                      color: hasStatement
                          ? AppColors.cardGradientStart
                          : AppColors.lightTextMuted,
                    ),
                    tooltip: AppStrings.uploadStatement,
                    onPressed: _isTyping ? null : _uploadStatement,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      maxLines: null,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _sendMessage,
                      decoration: const InputDecoration(
                        hintText: AppStrings.askDur,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 4, vertical: 8),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: _isListening
                        ? const Icon(Icons.mic, color: Colors.red)
                        : _isSpeaking
                            ? Icon(Icons.volume_up,
                                color: AppColors.cardGradientStart)
                            : Icon(
                                Icons.mic_none_outlined,
                                color: _voiceMode
                                    ? AppColors.cardGradientStart
                                    : AppColors.lightTextMuted,
                              ),
                    tooltip: _isListening
                        ? 'Stop listening'
                        : _isSpeaking
                            ? 'Speaking…'
                            : 'Speak to Dur',
                    onPressed: _isTyping ? null : _toggleMic,
                  ),
                  IconButton(
                    icon: const Icon(Icons.send_rounded),
                    color: AppColors.cardGradientStart,
                    onPressed: _isTyping
                        ? null
                        : () => _sendMessage(_inputCtrl.text),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Bank statement summary banner ──────────────────────────────────────────

class _StatementBanner extends StatelessWidget {
  final List<BankTransactionModel> txns;

  const _StatementBanner({required this.txns});

  @override
  Widget build(BuildContext context) {
    final credits =
        txns.where((t) => t.isCredit).fold(0.0, (s, t) => s + t.amount);
    final debits =
        txns.where((t) => t.isDebit).fold(0.0, (s, t) => s + t.amount.abs());
    final netFlow = credits - debits;
    final isPositive = netFlow >= 0;

    // Top spending category
    final catTotals = <String, double>{};
    for (final t in txns.where((t) => t.isDebit)) {
      catTotals[t.category] = (catTotals[t.category] ?? 0) + t.amount.abs();
    }
    final topCat = catTotals.isEmpty
        ? null
        : catTotals.entries.reduce((a, b) => a.value > b.value ? a : b);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardGradientStart.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: AppColors.cardGradientStart.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Text('📊', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${txns.length} transactions · '
                  'In ${CurrencyFormatter.compact(credits)} · '
                  'Out ${CurrencyFormatter.compact(debits)}',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: AppColors.cardGradientStart,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      'Net: ${isPositive ? '+' : ''}${CurrencyFormatter.compact(netFlow)}',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: isPositive
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFD32F2F),
                      ),
                    ),
                    if (topCat != null) ...[
                      Text(
                        '  ·  Top: ${topCat.key}',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.lightTextMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Listening banner ───────────────────────────────────────────────────────

class _ListeningBanner extends StatelessWidget {
  final String transcript;
  const _ListeningBanner({required this.transcript});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.red.withValues(alpha: 0.06),
      child: Row(
        children: [
          const Icon(Icons.mic, color: Colors.red, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              transcript.isEmpty ? 'Listening…' : transcript,
              style: AppTextStyles.bodySmall.copyWith(
                color: transcript.isEmpty
                    ? AppColors.lightTextMuted
                    : AppColors.lightTextPrimary,
                fontStyle: transcript.isEmpty
                    ? FontStyle.italic
                    : FontStyle.normal,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Quick prompts full-screen view ─────────────────────────────────────────

class _QuickPromptsView extends StatelessWidget {
  final ValueChanged<String> onPrompt;
  final VoidCallback onUpload;
  final List<ChatMessageModel> messages;

  const _QuickPromptsView({
    required this.onPrompt,
    required this.onUpload,
    required this.messages,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            children: messages.map((m) => MessageBubble(message: m)).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Upload CTA
              GestureDetector(
                onTap: onUpload,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: AppColors.cardGradientStart.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.cardGradientStart.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.upload_file_outlined,
                          color: AppColors.cardGradientStart, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(AppStrings.uploadStatement,
                                style: AppTextStyles.bodyMedium.copyWith(
                                    color: AppColors.cardGradientStart,
                                    fontWeight: FontWeight.w600)),
                            Text(
                              'CSV or PDF — Dur analyzes spending and gives accountant-level advice',
                              style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.lightTextMuted),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios,
                          size: 14, color: AppColors.cardGradientStart),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),
              Text('Or ask a question',
                  style: AppTextStyles.labelLarge),
              const SizedBox(height: 12),

              ..._quickPrompts.map(
                (p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    onTap: () => onPrompt(p),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.lightSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.lightBorder),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(p,
                                style: AppTextStyles.bodyMedium),
                          ),
                          const Icon(Icons.arrow_forward_ios,
                              size: 14,
                              color: AppColors.lightTextMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
