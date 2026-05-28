import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:intl/intl.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/features/trading/data/trading_repository.dart';
import 'package:opendur/features/trading/domain/trade_model.dart';
import 'package:opendur/features/trading/presentation/trading_providers.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';

// ── Pair / timeframe constants ────────────────────────────────────────────────

class _Pair {
  final String label;
  final String tvSymbol;
  const _Pair(this.label, this.tvSymbol);
}

class _Tf {
  final String label;
  final String interval;
  const _Tf(this.label, this.interval);
}

const _pairs = [
  _Pair('EUR/USD', 'FX:EURUSD'),
  _Pair('XAU/USD', 'TVC:GOLD'),
  _Pair('XAG/USD', 'TVC:SILVER'),
];

const _timeframes = [
  _Tf('1m', '1'),
  _Tf('5m', '5'),
  _Tf('1h', '60'),
];

// ── Screen ────────────────────────────────────────────────────────────────────

class TradingScreen extends ConsumerStatefulWidget {
  const TradingScreen({super.key});

  @override
  ConsumerState<TradingScreen> createState() => _TradingScreenState();
}

class _TradingScreenState extends ConsumerState<TradingScreen>
    with SingleTickerProviderStateMixin {

  static DateTime? _lastProactiveAt;
  static const _proactiveCooldown = Duration(minutes: 30);

  late final TabController _tabController;
  WebViewController? _mobileCtrl;        // Android / iOS
  WebviewController? _winCtrl;           // Windows
  bool _chartError = false;

  int _pairIdx = 0;
  int _tfIdx   = 0;

  String? _analysis;
  bool    _analysisLoading = false;
  bool    _geoExpanded     = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _proactive();
      if (defaultTargetPlatform == TargetPlatform.windows) {
        _initWindowsChart();
      } else {
        _initMobileChart();
      }
    });
  }

  void _initMobileChart() {
    try {
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.white)
        ..loadHtmlString(_chartHtml(_pairs[0].tvSymbol, _timeframes[0].interval));
      if (mounted) setState(() => _mobileCtrl = ctrl);
    } catch (e) {
      debugPrint('[TradingScreen] Mobile WebView: $e');
      if (mounted) setState(() => _chartError = true);
    }
  }

  Future<void> _initWindowsChart() async {
    try {
      final ctrl = WebviewController();
      await ctrl.initialize();
      await ctrl.loadStringContent(
        _chartHtml(_pairs[0].tvSymbol, _timeframes[0].interval),
      );
      if (mounted) setState(() => _winCtrl = ctrl);
    } catch (e) {
      debugPrint('[TradingScreen] Windows WebView: $e');
      if (mounted) setState(() => _chartError = true);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _winCtrl?.dispose();
    super.dispose();
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  void _reloadChart() {
    final html = _chartHtml(_pairs[_pairIdx].tvSymbol, _timeframes[_tfIdx].interval);
    if (defaultTargetPlatform == TargetPlatform.windows) {
      _winCtrl?.loadStringContent(html);
    } else {
      _mobileCtrl?.loadHtmlString(html);
    }
  }

  String _chartHtml(String symbol, String interval) => '''
<!DOCTYPE html><html>
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1"/>
  <style>*{margin:0;padding:0;box-sizing:border-box}html,body{height:100%;background:#fff}
  #tv{height:100vh;width:100%}</style>
</head>
<body>
  <div id="tv"></div>
  <script src="https://s3.tradingview.com/tv.js"></script>
  <script>
    new TradingView.widget({
      "autosize":true,"symbol":"$symbol","interval":"$interval",
      "timezone":"Asia/Tokyo","theme":"light","style":"1","locale":"en",
      "toolbar_bg":"#f8f9fa","enable_publishing":false,"hide_top_toolbar":false,
      "save_image":false,"studies":["RSI@tv-basicstudies","Volume@tv-basicstudies"],
      "container_id":"tv"
    });
  </script>
</body></html>
''';

  Future<void> _proactive() async {
    final last = _TradingScreenState._lastProactiveAt;
    if (last != null && DateTime.now().difference(last) < _proactiveCooldown) return;
    try {
      final reply = await TradingRepository().getAnalysis(isProactive: true);
      if (reply.isNotEmpty && mounted) {
        _TradingScreenState._lastProactiveAt = DateTime.now();
        setState(() => _analysis = reply);
        VoiceService.instance.speak(reply);
      }
    } catch (_) {}
  }

  Future<void> _fetchAnalysis({String message = ''}) async {
    setState(() { _analysisLoading = true; _geoExpanded = false; });
    try {
      final q = message.isNotEmpty
          ? message
          : 'Analyze ${_pairs[_pairIdx].label} on the ${_timeframes[_tfIdx].label} chart. '
            'Search for live price, RSI, volume, key levels, session context, and any news.';
      final reply = await TradingRepository().getAnalysis(message: q);
      if (mounted) {
        setState(() => _analysis = reply);
        if (reply.isNotEmpty) VoiceService.instance.speak(reply);
      }
    } catch (e) {
      if (mounted) setState(() => _analysis = 'Error: $e');
    } finally {
      if (mounted) setState(() => _analysisLoading = false);
    }
  }

  Future<void> _analyzeCSV(PlatformFile file) async {
    setState(() { _analysisLoading = true; _geoExpanded = false; });
    try {
      final path = file.path;
      if (path == null) throw Exception('Cannot access file path');
      final result = await TradingRepository().analyzeCSV(path);
      if (mounted) {
        setState(() => _analysis = result.reply);
        if (result.reply.isNotEmpty) VoiceService.instance.speak(result.reply);
        _showInvestmentBanner(result.investmentAction, result.netPnl);
      }
    } catch (e) {
      if (mounted) setState(() => _analysis = 'Error analyzing CSV: $e');
    } finally {
      if (mounted) setState(() => _analysisLoading = false);
    }
  }

  void _showInvestmentBanner(String action, double netPnl) {
    if (action != 'created' && action != 'updated') return;
    final pnlStr = netPnl >= 0
        ? '+\$${netPnl.toStringAsFixed(2)}'
        : '-\$${netPnl.abs().toStringAsFixed(2)}';
    final msg = action == 'created'
        ? 'Trading investment created ($pnlStr net P&L). View it in the Investments tab.'
        : 'Trading investment updated ($pnlStr added). Check your portfolio.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<String> _parsePrices(String text) {
    final rx = RegExp(r'\b\d{1,5}[,]?\d{0,3}\.\d{2,5}\b');
    return rx.allMatches(text).map((m) => m.group(0)!).toSet().take(8).toList();
  }

  List<String> _parseGeo(String text) {
    const kw = [
      'china', 'usa', 'us ', 'federal reserve', 'fed ', 'ecb', 'europe',
      'war', 'conflict', 'sanction', 'election', 'crisis', 'geopolit',
      'inflation', 'nfp', 'cpi', 'fomc', 'powell', 'tariff', 'trade war',
      'middle east', 'ukraine', 'russia', 'opec', 'oil',
    ];
    return text
        .split(RegExp(r'(?<=[.!?])\s+'))
        .where((s) { final l = s.toLowerCase(); return kw.any(l.contains); })
        .toList();
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tradesAsync = ref.watch(tradesProvider);
    final statsAsync  = ref.watch(tradeStatsProvider);
    final onLog       = _tabController.index == 1;

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: AppColors.lightSurface,
        iconTheme: const IconThemeData(color: AppColors.lightTextPrimary),
        title: Text('Trade Log', style: AppTextStyles.headlineMedium),
        actions: [
          IconButton(
            icon: const Icon(Icons.psychology_outlined),
            tooltip: 'Ask DUR',
            onPressed: () => _showAskSheet(context),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.investmentsColor,
          indicatorColor: AppColors.investmentsColor,
          tabs: const [Tab(text: 'Markets'), Tab(text: 'Log')],
        ),
      ),
      floatingActionButton: onLog
          ? FloatingActionButton.extended(
              onPressed: () => _showAddTradeSheet(context),
              backgroundColor: AppColors.investmentsColor,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log trade'),
            )
          : null,
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMarketsTab(),
          _buildLogTab(tradesAsync, statsAsync),
        ],
      ),
    );
  }

  // ── Markets tab ───────────────────────────────────────────────────────────────

  Widget _buildMarketsTab() {
    final prices      = _analysis != null ? _parsePrices(_analysis!)  : <String>[];
    final geoSentences = _analysis != null ? _parseGeo(_analysis!)    : <String>[];

    return Column(
      children: [
        // Pair + timeframe selectors
        Container(
          color: AppColors.lightSurface,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: List.generate(_pairs.length, (i) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(_pairs[i].label, style: const TextStyle(fontSize: 12)),
                    selected: _pairIdx == i,
                    onSelected: (_) { setState(() => _pairIdx = i); _reloadChart(); },
                    selectedColor: AppColors.investmentsColor.withValues(alpha: 0.18),
                  ),
                )),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text('TF:', style: AppTextStyles.labelSmall.copyWith(color: AppColors.lightTextMuted)),
                  const SizedBox(width: 8),
                  ...List.generate(_timeframes.length, (i) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(_timeframes[i].label, style: const TextStyle(fontSize: 12)),
                      selected: _tfIdx == i,
                      onSelected: (_) { setState(() => _tfIdx = i); _reloadChart(); },
                      selectedColor: AppColors.investmentsColor.withValues(alpha: 0.18),
                    ),
                  )),
                ],
              ),
            ],
          ),
        ),

        // TradingView chart — platform-specific WebView
        SizedBox(
          height: 300,
          child: _chartError
              ? Container(
                  color: AppColors.lightSurface,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.candlestick_chart_outlined,
                            size: 42, color: AppColors.investmentsColor),
                        const SizedBox(height: 12),
                        Text('Chart needs a one-time build',
                            style: AppTextStyles.labelMedium),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.lightBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.lightBorder),
                          ),
                          child: Text(
                            'flutter clean\nflutter run -d windows',
                            style: AppTextStyles.labelSmall.copyWith(
                                color: AppColors.lightTextMuted,
                                fontFamily: 'monospace'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Run once in the terminal, then hot-restart works.',
                          style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.lightTextSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : defaultTargetPlatform == TargetPlatform.windows
                  ? (_winCtrl == null
                      ? const Center(child: CircularProgressIndicator())
                      : Webview(_winCtrl!))
                  : (_mobileCtrl == null
                      ? const Center(child: CircularProgressIndicator())
                      : WebViewWidget(controller: _mobileCtrl!)),
        ),

        // Analysis panel
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _analysisLoading ? null : _fetchAnalysis,
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.investmentsColor),
                    icon: _analysisLoading
                        ? const SizedBox(height: 16, width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(_analysisLoading ? 'Analyzing…' : 'Get DUR Analysis'),
                  ),
                ),

                if (_analysis != null) ...[
                  const SizedBox(height: 14),

                  // Key price levels
                  if (prices.isNotEmpty) ...[
                    Text('Key Levels', style: AppTextStyles.labelMedium),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: prices.map((p) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.investmentsColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.investmentsColor.withValues(alpha: 0.35)),
                        ),
                        child: Text(p, style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.investmentsColor,
                          fontWeight: FontWeight.w700,
                        )),
                      )).toList(),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Full analysis text
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.lightSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.lightBorder),
                    ),
                    child: Text(_analysis!, style: AppTextStyles.bodySmall),
                  ),

                  // Geopolitical section
                  if (geoSentences.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () => setState(() => _geoExpanded = !_geoExpanded),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFFCC02)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.public_rounded, size: 18, color: Color(0xFFE65100)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Geopolitical Factors (${geoSentences.length})',
                                style: AppTextStyles.labelMedium.copyWith(color: const Color(0xFFE65100)),
                              ),
                            ),
                            Icon(
                              _geoExpanded ? Icons.expand_less : Icons.expand_more,
                              color: const Color(0xFFE65100),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_geoExpanded)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFFCC02)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: geoSentences.map((s) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('• ', style: TextStyle(color: Color(0xFFE65100))),
                                Expanded(child: Text(s.trim(), style: AppTextStyles.bodySmall)),
                              ],
                            ),
                          )).toList(),
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Log tab ───────────────────────────────────────────────────────────────────

  Widget _buildLogTab(AsyncValue<List<TradeModel>> tradesAsync,
      AsyncValue<Map<String, dynamic>> statsAsync) {
    return Column(
      children: [
        statsAsync.when(
          loading: () => LoadingShimmer(
            child: Container(height: 72, color: AppColors.lightSurface),
          ),
          error: (_, _) => const SizedBox.shrink(),
          data: (s) => _StatsBar(stats: s),
        ),
        Expanded(
          child: tradesAsync.when(
            loading: () => const ShimmerList(),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (trades) {
              if (trades.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('📊', style: TextStyle(fontSize: 48)),
                      const SizedBox(height: 12),
                      Text('No trades yet', style: AppTextStyles.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        'Log a trade to start tracking your performance.',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.lightTextSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                itemCount: trades.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _TradeTile(
                  trade: trades[i],
                  onClose: () => _showCloseTradeDialog(context, trades[i]),
                  onDelete: () => _deleteTrade(trades[i].id),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────────────

  Future<void> _showAskSheet(BuildContext context) async {
    final ctrl = TextEditingController();
    PlatformFile? pickedFile;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ask DUR', style: AppTextStyles.headlineSmall),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: pickedFile == null,
                decoration: const InputDecoration(
                  hintText: 'e.g. Should I long gold right now?',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (pickedFile != null) ...[
                    const Icon(Icons.attach_file, size: 16, color: AppColors.lightTextSecondary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        pickedFile!.name,
                        style: const TextStyle(fontSize: 13, color: AppColors.lightTextSecondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => setSheetState(() => pickedFile = null),
                    ),
                  ] else
                    TextButton.icon(
                      icon: const Icon(Icons.attach_file, size: 16),
                      label: const Text('Attach CSV'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.lightTextSecondary,
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () async {
                        final result = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: ['csv'],
                        );
                        if (result != null) {
                          setSheetState(() => pickedFile = result.files.single);
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (pickedFile != null) {
                      _analyzeCSV(pickedFile!);
                    } else {
                      _fetchAnalysis(message: ctrl.text.trim());
                    }
                    if (_tabController.index != 0) _tabController.animateTo(0);
                  },
                  child: Text(pickedFile != null ? 'Analyze CSV' : 'Ask'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddTradeSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddTradeSheet(
        onSubmit: (symbol, type, entryDate, entryPrice, reasoning) async {
          await TradingRepository().createTrade(
            symbol: symbol,
            type: type,
            entryDate: entryDate,
            entryPrice: entryPrice,
            reasoning: reasoning,
          );
          if (mounted) {
            ref.invalidate(tradesProvider);
            ref.invalidate(tradeStatsProvider);
          }
        },
      ),
    );
  }

  Future<void> _showCloseTradeDialog(BuildContext context, TradeModel trade) async {
    final exitCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Close ${trade.symbol}'),
        content: TextField(
          controller: exitCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Exit price'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Close trade')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final exitPrice = double.tryParse(exitCtrl.text.replaceAll(',', ''));
    if (exitPrice == null) return;
    await TradingRepository().closeTrade(trade.id, exitPrice: exitPrice, exitDate: DateTime.now());
    if (mounted) {
      ref.invalidate(tradesProvider);
      ref.invalidate(tradeStatsProvider);
    }
  }

  Future<void> _deleteTrade(String id) async {
    await TradingRepository().deleteTrade(id);
    if (mounted) {
      ref.invalidate(tradesProvider);
      ref.invalidate(tradeStatsProvider);
    }
  }
}

// ── Stats bar ─────────────────────────────────────────────────────────────────

class _StatsBar extends StatelessWidget {
  final Map<String, dynamic> stats;
  const _StatsBar({required this.stats});

  @override
  Widget build(BuildContext context) {
    final winRate = (stats['win_rate_pct'] as num? ?? 0).toDouble();
    final avgPL   = (stats['avg_profit_loss'] as num? ?? 0).toDouble();
    final open    = stats['open_trades'] as int? ?? 0;
    final best    = stats['best_symbol'] as String?;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.lightSurface,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _StatChip(
            label: 'Win rate',
            value: '${winRate.toStringAsFixed(1)}%',
            color: winRate >= 50 ? AppColors.positive : AppColors.negative,
          ),
          _StatChip(
            label: 'Avg P&L',
            value: CurrencyFormatter.compact(avgPL, currency: 'UGX'),
            color: avgPL >= 0 ? AppColors.positive : AppColors.negative,
          ),
          _StatChip(label: 'Open', value: '$open', color: AppColors.info),
          if (best != null)
            _StatChip(label: 'Best', value: best, color: AppColors.investmentsColor),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label, value;
  final Color color;
  const _StatChip({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: AppTextStyles.labelLarge.copyWith(color: color)),
      Text(label, style: AppTextStyles.labelSmall.copyWith(color: AppColors.lightTextMuted)),
    ],
  );
}

// ── Trade tile ────────────────────────────────────────────────────────────────

class _TradeTile extends StatelessWidget {
  final TradeModel trade;
  final VoidCallback onClose, onDelete;
  const _TradeTile({required this.trade, required this.onClose, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final (badgeColor, outcomeLabel) = switch (trade.outcome) {
      TradeOutcome.win  => (AppColors.positive, 'Win'),
      TradeOutcome.loss => (AppColors.negative, 'Loss'),
      _                 => (AppColors.lightTextSecondary, 'Open'),
    };
    final typeColor = trade.type == TradeType.long ? AppColors.positive : AppColors.negative;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(trade.symbol, style: AppTextStyles.labelLarge),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(trade.type.label,
                  style: AppTextStyles.labelSmall.copyWith(color: typeColor)),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                trade.isOpen
                    ? outcomeLabel
                    : '${trade.plOrZero >= 0 ? '+' : ''}${CurrencyFormatter.compact(trade.plOrZero, currency: 'UGX')}',
                style: AppTextStyles.labelSmall.copyWith(color: badgeColor),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            'Entry: ${CurrencyFormatter.compact(trade.entryPrice, currency: 'UGX')}  •  '
            '${DateFormat('dd MMM yyyy').format(trade.entryDate)}',
            style: AppTextStyles.labelSmall.copyWith(color: AppColors.lightTextSecondary),
          ),
          if (trade.reasoning.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(trade.reasoning,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.lightTextMuted),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ],
          if (trade.isOpen) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onDelete, child: const Text('Delete')),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: onClose, child: const Text('Close trade')),
              ],
            ),
          ] else ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onDelete, child: const Text('Delete')),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Add trade sheet ───────────────────────────────────────────────────────────

class _AddTradeSheet extends StatefulWidget {
  final Future<void> Function(
    String symbol,
    TradeType type,
    DateTime entryDate,
    double entryPrice,
    String reasoning,
  ) onSubmit;
  const _AddTradeSheet({required this.onSubmit});

  @override
  State<_AddTradeSheet> createState() => _AddTradeSheetState();
}

class _AddTradeSheetState extends State<_AddTradeSheet> {
  final _symbolCtrl    = TextEditingController();
  final _priceCtrl     = TextEditingController();
  final _reasoningCtrl = TextEditingController();
  TradeType _type     = TradeType.long;
  DateTime  _entryDate = DateTime.now();
  bool      _loading   = false;

  @override
  void dispose() {
    _symbolCtrl.dispose();
    _priceCtrl.dispose();
    _reasoningCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final symbol = _symbolCtrl.text.trim();
    final price  = double.tryParse(_priceCtrl.text.replaceAll(',', ''));
    if (symbol.isEmpty || price == null) return;
    setState(() => _loading = true);
    try {
      await widget.onSubmit(symbol, _type, _entryDate, price, _reasoningCtrl.text.trim());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Log a trade', style: AppTextStyles.headlineSmall),
          const SizedBox(height: 16),
          TextField(
            controller: _symbolCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Symbol (e.g. MTNUG, BTC)'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Text('Direction:', style: AppTextStyles.labelMedium),
            const SizedBox(width: 12),
            ChoiceChip(
              label: const Text('Long'),
              selected: _type == TradeType.long,
              onSelected: (_) => setState(() => _type = TradeType.long),
              selectedColor: AppColors.positive.withValues(alpha: 0.2),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Short'),
              selected: _type == TradeType.short,
              onSelected: (_) => setState(() => _type = TradeType.short),
              selectedColor: AppColors.negative.withValues(alpha: 0.2),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _priceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Entry price'),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Entry date: ${DateFormat('dd MMM yyyy').format(_entryDate)}',
              style: AppTextStyles.labelMedium,
            ),
            trailing: const Icon(Icons.calendar_today_outlined, size: 18),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _entryDate,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (picked != null) setState(() => _entryDate = picked);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasoningCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Reasoning (optional)',
              hintText: 'Why did you take this trade?',
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(
                      height: 18, width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Log trade'),
            ),
          ),
        ],
      ),
    );
  }
}
