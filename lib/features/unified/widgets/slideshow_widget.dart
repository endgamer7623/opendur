import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/providers/exchange_rate_provider.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/exchange_rate_service.dart';

// ── Providers ─────────────────────────────────────────────────────────────────

final _newsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  try {
    final res = await ApiService.instance
        .get<Map<String, dynamic>>('/news/headlines?limit=12');
    final items = ((res.data?['headlines'] as List?) ?? [])
        .cast<Map<String, dynamic>>();
    debugPrint('📰 [News] Loaded ${items.length} headlines');
    return items;
  } catch (e) {
    debugPrint('📰 [News] Failed: $e');
    return [];
  }
});

// ── Quote — fetched from backend, hardcoded fallback when offline ─────────────

class _Quote {
  final String quote;
  final String speaker;
  final String? imageUrl;
  const _Quote(this.quote, this.speaker, {this.imageUrl});
}

final _quoteProvider = FutureProvider<_Quote>((ref) async {
  try {
    final res = await ApiService.instance
        .get<Map<String, dynamic>>('/insight/quote');
    final q = res.data?['quote'] as String? ?? '';
    final s = res.data?['speaker'] as String? ?? '';
    final img = res.data?['image_url'] as String?;
    if (q.isNotEmpty && s.isNotEmpty) return _Quote(q, s, imageUrl: img);
  } catch (e) {
    debugPrint('💡 [Insight] Failed: $e');
  }
  // Hardcoded offline fallback
  const fallback = [
    _Quote('The hardest choices require the strongest wills.', 'Thanos'),
    _Quote('It is better to be feared than loved, if you cannot be both.', 'Machiavelli'),
    _Quote('Impossible is a word found only in the dictionary of fools.', 'Napoleon'),
    _Quote('Chaos isn\'t a pit. Chaos is a ladder.', 'Petyr Baelish'),
    _Quote('Stay hungry, stay foolish.', 'Steve Jobs'),
    _Quote('You have power over your mind, not outside events.', 'Marcus Aurelius'),
    _Quote('Float like a butterfly, sting like a bee.', 'Muhammad Ali'),
    _Quote('Imagination is more important than knowledge.', 'Albert Einstein'),
    _Quote('We suffer more in imagination than in reality.', 'Seneca'),
    _Quote('When you play the game of thrones, you win or you die.', 'Cersei Lannister'),
    _Quote('The greatest trick the Devil ever pulled was convincing the world he didn\'t exist.', 'Keyser Söze'),
    _Quote('Smile, because it confuses people.', 'Joker'),
    _Quote('Peace was never an option.', 'Magneto'),
    _Quote('Pain plus reflection equals progress.', 'Ray Dalio'),
    _Quote('That which does not kill us makes us stronger.', 'Nietzsche'),
    _Quote('The most important rule is to play great defence, not great offence.', 'Paul Tudor Jones'),
  ];
  final day = DateTime.now().difference(DateTime(DateTime.now().year, 1, 1)).inDays;
  return fallback[day % fallback.length];
});

// ── Slide descriptor ───────────────────────────────────────────────────────────

enum _SlideKind { rates, insight, news, orb }

class _SlideDesc {
  final _SlideKind kind;
  final int newsIndex;
  final int duration; // seconds
  const _SlideDesc(this.kind, {this.newsIndex = 0, required this.duration});
}

// ── Fixed 7-slide schedule ────────────────────────────────────────────────────
//
//  rates(10) → insight(10) → news[slot 0..3](10 each) → orb(60)
//  Each news slot independently tracks which pool item it's showing.
//  A pool item is shown 3 times in its slot before advancing to the next
//  item 4 positions ahead (keeping slots non-overlapping in the pool).

const _kNewsSlots = 4;
const _kSchedule = [
  _SlideDesc(_SlideKind.rates, duration: 10),
  _SlideDesc(_SlideKind.insight, duration: 10),
  _SlideDesc(_SlideKind.news, newsIndex: 0, duration: 10),
  _SlideDesc(_SlideKind.news, newsIndex: 1, duration: 10),
  _SlideDesc(_SlideKind.news, newsIndex: 2, duration: 10),
  _SlideDesc(_SlideKind.news, newsIndex: 3, duration: 10),
  _SlideDesc(_SlideKind.orb, duration: 60),
];

// ── Main slideshow ────────────────────────────────────────────────────────────

class SlideshowWidget extends ConsumerStatefulWidget {
  final VoidCallback onOpenFinances;
  const SlideshowWidget({required this.onOpenFinances, super.key});

  @override
  ConsumerState<SlideshowWidget> createState() => _SlideshowWidgetState();
}

class _SlideshowWidgetState extends ConsumerState<SlideshowWidget> {
  int _current = 0;
  Timer? _timer;

  // Each of the 4 news slots tracks which pool item it's currently showing
  // and how many times it has been shown. After 3 shows it advances by 4
  // (so slots never collide in the pool).
  final _newsSlotIndex = List<int>.generate(_kNewsSlots, (i) => i);
  final _newsSlotCount = List<int>.filled(_kNewsSlots, 0);

  @override
  void initState() {
    super.initState();
    _scheduleNext();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _scheduleNext() {
    _timer?.cancel();
    final secs = _kSchedule[_current % _kSchedule.length].duration;
    _timer = Timer(Duration(seconds: secs), _advance);
  }

  void _advance() {
    if (!mounted) return;
    final news = ref.read(_newsProvider).valueOrNull ?? [];
    final curr = _kSchedule[_current % _kSchedule.length];

    // Count this showing; rotate slot when it hits 3
    if (curr.kind == _SlideKind.news && news.length >= _kNewsSlots) {
      final si = curr.newsIndex;
      _newsSlotCount[si]++;
      if (_newsSlotCount[si] >= 3) {
        _newsSlotIndex[si] = (_newsSlotIndex[si] + _kNewsSlots) % news.length;
        _newsSlotCount[si] = 0;
      }
    }

    setState(() => _current = (_current + 1) % _kSchedule.length);
    _scheduleNext();
  }

  @override
  Widget build(BuildContext context) {
    final newsAsync = ref.watch(_newsProvider);
    final news = newsAsync.valueOrNull ?? [];

    final idx = _current % _kSchedule.length;
    final slide = _kSchedule[idx];

    Widget content;
    switch (slide.kind) {
      case _SlideKind.rates:
        content = _RatesSlide(
          onTap: widget.onOpenFinances,
          key: const ValueKey('rates'),
        );
      case _SlideKind.insight:
        content = const _InsightSlide(key: ValueKey('insight'));
      case _SlideKind.news:
        final si = slide.newsIndex;
        if (news.length >= _kNewsSlots) {
          final poolIdx = _newsSlotIndex[si] % news.length;
          content = _NewsSlide(
            item: news[poolIdx],
            key: ValueKey('news_${si}_${_newsSlotIndex[si]}'),
          );
        } else if (news.isNotEmpty) {
          content = _NewsSlide(
            item: news[si % news.length],
            key: ValueKey('news_${si}_fallback'),
          );
        } else {
          content = const _NewsLoading(key: ValueKey('news_loading'));
        }
      case _SlideKind.orb:
        content = const _OrbSlide(key: ValueKey('orb'));
    }

    return Column(
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            transitionBuilder: (child, anim) =>
                FadeTransition(opacity: anim, child: child),
            child: content,
          ),
        ),
        const SizedBox(height: 6),
        _Dots(total: _kSchedule.length, current: idx),
        const SizedBox(height: 2),
      ],
    );
  }
}

// ── Progress dots ─────────────────────────────────────────────────────────────

class _Dots extends StatelessWidget {
  final int total;
  final int current;
  const _Dots({required this.total, required this.current});

  @override
  Widget build(BuildContext context) {
    final count = math.min(total, 9);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == current % count;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          width: active ? 14 : 5,
          height: 4,
          decoration: BoxDecoration(
            color: active
                ? AppColors.durGold
                : AppColors.durTextMuted.withAlpha(90),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}

// ── Slide: Exchange Rates ─────────────────────────────────────────────────────

// ── Slide: Live Rates ─────────────────────────────────────────────────────────

class _RatesSlide extends ConsumerWidget {
  final VoidCallback onTap;
  const _RatesSlide({required this.onTap, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ratesAsync = ref.watch(exchangeRatesProvider);
    final chartAsync = ref.watch(eurUsdChartProvider);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.durSurface.withAlpha(120),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.durBorder.withAlpha(80)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                const Icon(Icons.currency_exchange_rounded,
                    color: AppColors.durGold, size: 11),
                const SizedBox(width: 5),
                const Text('LIVE RATES',
                    style: TextStyle(
                        color: AppColors.durGold,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2)),
                const Spacer(),
                Text('tap →',
                    style: TextStyle(
                        color: AppColors.durTextMuted.withAlpha(150),
                        fontSize: 9)),
              ],
            ),
            const SizedBox(height: 6),

            // USD/UGX and JPY/UGX with trend
            ratesAsync.when(
              loading: () => const SizedBox(
                height: 40,
                child: Center(
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 1.5, color: AppColors.durGold),
                  ),
                ),
              ),
              error: (_, _) => const SizedBox(
                height: 44,
                child: Center(
                  child: Text('Rates unavailable',
                      style:
                          TextStyle(color: AppColors.durTextMuted, fontSize: 10)),
                ),
              ),
              data: (r) => _UgxRatesPanel(rates: r),
            ),

            const SizedBox(height: 5),
            Divider(color: AppColors.durBorder.withAlpha(60), height: 1),
            const SizedBox(height: 5),

            // EUR/USD chart + bid/ask
            chartAsync.when(
              loading: () => const SizedBox(
                height: 70,
                child: Center(
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 1.5, color: AppColors.durGold),
                  ),
                ),
              ),
              error: (_, _) => const SizedBox(
                height: 70,
                child: Center(
                  child: Text('Chart unavailable',
                      style:
                          TextStyle(color: AppColors.durTextMuted, fontSize: 10)),
                ),
              ),
              data: (d) => _EurUsdPanel(data: d),
            ),
          ],
        ),
      ),
    );
  }
}

// ── USD/UGX & JPY/UGX rows with trend colour ─────────────────────────────────

class _UgxRatesPanel extends StatelessWidget {
  final Map<String, dynamic> rates;
  const _UgxRatesPanel({required this.rates});

  static String _fmtUgx(dynamic v) {
    if (v == null) return '—';
    final n = (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0.0);
    return n.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      (
        'USD → UGX',
        _fmtUgx(rates['usd_to_ugx']),
        rates['usd_ugx_trend'] as String? ?? 'flat',
      ),
      (
        'JPY → UGX',
        _fmtUgx(rates['jpy_to_ugx']),
        rates['jpy_ugx_trend'] as String? ?? 'flat',
      ),
    ];

    return Column(
      children: rows.map((row) {
        final trend = row.$3;
        final isUp = trend == 'up';
        final isDown = trend == 'down';
        final trendColor = isUp
            ? const Color(0xFF26A69A)   // green — UGX strengthened
            : isDown
                ? const Color(0xFFEF5350) // red — UGX weakened
                : AppColors.durTextMuted;
        final trendIcon = isUp
            ? Icons.arrow_drop_up_rounded
            : isDown
                ? Icons.arrow_drop_down_rounded
                : Icons.remove_rounded;

        return Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(
            children: [
              Text(row.$1,
                  style: TextStyle(
                      color: AppColors.durTextMuted.withAlpha(200),
                      fontSize: 10,
                      fontWeight: FontWeight.w500)),
              const Spacer(),
              Text(row.$2,
                  style: const TextStyle(
                      color: AppColors.durTextPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()])),
              const SizedBox(width: 2),
              Icon(trendIcon, color: trendColor, size: 16),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ── EUR/USD sparkline + bid/ask ───────────────────────────────────────────────

class _EurUsdPanel extends StatelessWidget {
  final EurUsdData data;
  const _EurUsdPanel({required this.data});

  @override
  Widget build(BuildContext context) {
    final isUp = data.closes.length > 1 &&
        data.closes.last >= data.closes.first;
    final chartColor =
        isUp ? const Color(0xFF26A69A) : const Color(0xFFEF5350);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label + current price
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.durGold.withAlpha(22),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text('EUR/USD',
                  style: TextStyle(
                      color: AppColors.durGold,
                      fontSize: 9,
                      fontWeight: FontWeight.w700)),
            ),
            const Spacer(),
            Text(data.current.toStringAsFixed(5),
                style: TextStyle(
                    color: chartColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 4),

        // Sparkline
        SizedBox(
          height: 36,
          child: _EurUsdSparkline(closes: data.closes, color: chartColor),
        ),
        const SizedBox(height: 4),

        // Bid / Ask
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _BidAskChip(label: 'BID', value: data.bid,
                color: const Color(0xFFEF5350)),
            _BidAskChip(label: 'ASK', value: data.ask,
                color: const Color(0xFF26A69A)),
          ],
        ),
      ],
    );
  }
}

class _EurUsdSparkline extends StatelessWidget {
  final List<double> closes;
  final Color color;
  const _EurUsdSparkline({required this.closes, required this.color});

  @override
  Widget build(BuildContext context) {
    if (closes.length < 2) return const SizedBox.shrink();

    final minY = closes.reduce(math.min);
    final maxY = closes.reduce(math.max);
    final pad = (maxY - minY) * 0.15;

    final spots = closes
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value))
        .toList();

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        minX: 0,
        maxX: (closes.length - 1).toDouble(),
        minY: minY - pad,
        maxY: maxY + pad,
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: color,
            barWidth: 1.6,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              checkToShowDot: (spot, _) => spot.x == spots.last.x,
              getDotPainter: (p0, p1, p2, p3) => FlDotCirclePainter(
                radius: 2.5,
                color: color,
                strokeWidth: 0,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withAlpha(50), color.withAlpha(0)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BidAskChip extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _BidAskChip(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ',
            style: TextStyle(
                color: color,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5)),
        Text(value.toStringAsFixed(5),
            style: const TextStyle(
                color: AppColors.durTextPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                fontFeatures: [FontFeature.tabularFigures()])),
      ],
    );
  }
}

// ── Slide: Insight quote with speaker portrait background ────────────────────

class _InsightSlide extends ConsumerWidget {
  const _InsightSlide({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quoteAsync = ref.watch(_quoteProvider);

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: quoteAsync.when(
        loading: () => Container(
          decoration: BoxDecoration(
            color: AppColors.durSurface.withAlpha(120),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Center(
            child: SizedBox(
              width: 16, height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 1.5, color: AppColors.durGold),
            ),
          ),
        ),
        error: (e, _) => const SizedBox.shrink(),
        data: (q) => Stack(
          fit: StackFit.expand,
          children: [
            // ── Portrait background ────────────────────────────────────
            if (q.imageUrl != null)
              CachedNetworkImage(
                imageUrl: q.imageUrl!,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(color: AppColors.durDark),
                errorWidget: (_, _, _) => Container(color: AppColors.durDark),
              )
            else
              Container(color: AppColors.durDark),

            // ── Dark gradient overlay ──────────────────────────────────
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.35, 1.0],
                  colors: [
                    Color(0x88000000),
                    Color(0x55000000),
                    Color(0xDD000000),
                  ],
                ),
              ),
            ),

            // ── Quote text ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Label
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.durGold,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('INSIGHT',
                            style: TextStyle(
                              color: AppColors.durDark,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            )),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Quote
                  Text(
                    '"${q.quote}"',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      height: 1.5,
                      fontStyle: FontStyle.italic,
                    ),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '— ${q.speaker}',
                    style: TextStyle(
                      color: AppColors.durGold.withAlpha(220),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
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

// ── Slide: News loading placeholder ──────────────────────────────────────────

class _NewsLoading extends StatelessWidget {
  const _NewsLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.durSurface.withAlpha(120),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 1.5, color: AppColors.durGold),
            ),
            SizedBox(height: 8),
            Text('Loading news…',
                style: TextStyle(color: AppColors.durTextMuted, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

// ── Slide: News item ─────────────────────────────────────────────────────────

class _NewsSlide extends StatelessWidget {
  final Map<String, dynamic> item;
  const _NewsSlide({required this.item, super.key});

  @override
  Widget build(BuildContext context) {
    final imageUrl = item['image_url'] as String?;
    final title = item['title'] as String? ?? '';
    final source = item['source'] as String? ?? 'News';

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background: image at ~55% visibility
          if (imageUrl != null)
            CachedNetworkImage(
              imageUrl: imageUrl,
              httpHeaders: const {
                'User-Agent': 'Mozilla/5.0 (compatible; opendur/1.0)',
              },
              fit: BoxFit.cover,
              color: Colors.black.withValues(alpha: 0.45),
              colorBlendMode: BlendMode.darken,
              placeholder: (_, _) =>
                  Container(color: AppColors.durSurface.withAlpha(120)),
              errorWidget: (_, _, _) =>
                  Container(color: AppColors.durSurface.withAlpha(120)),
            )
          else
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.durSurface.withAlpha(150),
                    AppColors.durDark.withAlpha(180),
                  ],
                ),
              ),
            ),

          // Bottom fade: transparent → dark
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.25, 1.0],
                  colors: [
                    Colors.transparent,
                    AppColors.durDark.withAlpha(230),
                  ],
                ),
              ),
            ),
          ),

          // Headline pinned to bottom
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  source.toUpperCase(),
                  style: const TextStyle(
                      color: AppColors.durGold,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Slide: AI Orb ─────────────────────────────────────────────────────────────

class _OrbSlide extends ConsumerStatefulWidget {
  const _OrbSlide({super.key});

  @override
  ConsumerState<_OrbSlide> createState() => _OrbSlideState();
}

class _OrbSlideState extends ConsumerState<_OrbSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  int _hintIndex = 0;
  Timer? _hintTimer;

  static const _hints = [
    'Ask me to open any app',
    'Say "play" to queue music',
    'I can see and control your screen',
    'Try "what\'s the weather?"',
    'Say "open finances" anytime',
    'I remember our conversation',
  ];

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _hintTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() => _hintIndex = (_hintIndex + 1) % _hints.length);
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _hintTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (_, _) => CustomPaint(
            size: const Size(88, 88),
            painter: _OrbPainter(_pulse.value),
          ),
        ),
        const SizedBox(height: 8),
        const Text('DUR',
            style: TextStyle(
                color: AppColors.durGold,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.5)),
        const SizedBox(height: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 600),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.25),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
              child: child,
            ),
          ),
          child: Text(
            _hints[_hintIndex],
            key: ValueKey(_hintIndex),
            style: TextStyle(
              color: AppColors.durTextSecondary.withAlpha(200),
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
          ),
        ),
      ],
    );
  }
}

class _OrbPainter extends CustomPainter {
  final double t;
  _OrbPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final max = size.width / 2;

    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      canvas.drawCircle(
        c,
        max * 0.38 + max * 0.62 * p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = AppColors.durGold.withValues(alpha: (1 - p) * 0.35),
      );
    }

    // Glow
    canvas.drawCircle(
      c,
      max * 0.38,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.durGold.withValues(alpha: 0.85),
          AppColors.durGold.withValues(alpha: 0.2),
          AppColors.durGold.withValues(alpha: 0.0),
        ], stops: const [
          0,
          0.55,
          1
        ]).createShader(
            Rect.fromCircle(center: c, radius: max * 0.38)),
    );

    // Core dot
    canvas.drawCircle(
        c, max * 0.16, Paint()..color = AppColors.durGold.withValues(alpha: 0.95));
  }

  @override
  bool shouldRepaint(_OrbPainter old) => old.t != t;
}
