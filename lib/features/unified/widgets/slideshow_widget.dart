import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/providers/exchange_rate_provider.dart';
import 'package:opendur/core/services/api_service.dart';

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

// ── Villain quote — fetched from backend, hardcoded fallback when offline ──────

class _VillainQuote {
  final String quote;
  final String speaker;
  const _VillainQuote(this.quote, this.speaker);
}

final _villainQuoteProvider = FutureProvider<_VillainQuote>((ref) async {
  try {
    final res = await ApiService.instance
        .get<Map<String, dynamic>>('/insight/villain-quote');
    final q = res.data?['quote'] as String? ?? '';
    final s = res.data?['speaker'] as String? ?? '';
    if (q.isNotEmpty && s.isNotEmpty) return _VillainQuote(q, s);
  } catch (e) {
    debugPrint('💡 [Insight] Failed: $e');
  }
  // Hardcoded offline fallback
  const fallback = [
    _VillainQuote('The hardest choices require the strongest wills.', 'Thanos'),
    _VillainQuote('It is better to be feared than loved, if you cannot be both.', 'Machiavelli'),
    _VillainQuote('Impossible is a word found only in the dictionary of fools.', 'Napoleon'),
    _VillainQuote('Chaos isn\'t a pit. Chaos is a ladder.', 'Petyr Baelish'),
    _VillainQuote('A lion doesn\'t concern himself with the opinions of sheep.', 'Tywin Lannister'),
    _VillainQuote('We are the future, Charles — not them.', 'Magneto'),
    _VillainQuote('I am burdened with glorious purpose.', 'Loki'),
    _VillainQuote('Greed, for lack of a better word, is good.', 'Gordon Gekko'),
    _VillainQuote('Power is all about location, location, location.', 'Frank Underwood'),
    _VillainQuote('When you play the game of thrones, you win or you die.', 'Cersei Lannister'),
    _VillainQuote('The greatest trick the Devil ever pulled was convincing the world he didn\'t exist.', 'Keyser Söze'),
    _VillainQuote('Vanity — definitely my favourite sin.', 'Milton'),
    _VillainQuote('Smile, because it confuses people.', 'Joker'),
    _VillainQuote('Peace was never an option.', 'Magneto'),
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

class _RatesSlide extends ConsumerWidget {
  final VoidCallback onTap;
  const _RatesSlide({required this.onTap, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ratesAsync = ref.watch(exchangeRatesProvider);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.durSurface.withAlpha(120),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.durBorder.withAlpha(80)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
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
                Text('tap to expand  →',
                    style: TextStyle(
                        color: AppColors.durTextMuted.withAlpha(150),
                        fontSize: 9)),
              ],
            ),
            const SizedBox(height: 10),
            ratesAsync.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 1.5, color: AppColors.durGold),
                ),
              ),
              error: (_, _) => const Text('Rates unavailable',
                  style: TextStyle(
                      color: AppColors.durTextMuted, fontSize: 11)),
              data: (r) => _RatesGrid(rates: r),
            ),
          ],
        ),
      ),
    );
  }
}

class _RatesGrid extends StatelessWidget {
  final Map<String, dynamic> rates;
  const _RatesGrid({required this.rates});

  String _fmt(dynamic v, int dec) {
    if (v == null) return '—';
    final n = (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0.0);
    if (dec == 0) {
      return n.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    }
    return n.toStringAsFixed(dec);
  }

  @override
  Widget build(BuildContext context) {
    final pairs = [
      ('EUR/USD', _fmt(rates['eur_to_usd'], 4)),
      ('USD/UGX', _fmt(rates['usd_to_ugx'], 0)),
      ('JPY/USD', _fmt(rates['jpy_to_usd'], 5)),
      ('UGX/USD', _fmt(rates['ugx_to_usd'], 6)),
    ];

    return Column(
      children: pairs.map((pair) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            children: [
              Container(
                width: 52,
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.durGold.withAlpha(22),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(pair.$1,
                    style: const TextStyle(
                        color: AppColors.durGold,
                        fontSize: 9,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Text(pair.$2,
                  style: const TextStyle(
                      color: AppColors.durTextPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ── Slide: AI Insight (villain quote) ────────────────────────────────────────

class _InsightSlide extends ConsumerWidget {
  const _InsightSlide({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quoteAsync = ref.watch(_villainQuoteProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.durSurface.withAlpha(120),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.durBorder.withAlpha(80)),
      ),
      child: quoteAsync.when(
        loading: () => const Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
                strokeWidth: 1.5, color: AppColors.durGold),
          ),
        ),
        error: (_, _) => const SizedBox.shrink(),
        data: (vq) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: AppColors.durGold,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Center(
                    child: Text(
                      'D',
                      style: TextStyle(
                        color: AppColors.durDark,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'VILLAIN QUOTE',
                  style: TextStyle(
                    color: AppColors.durGold,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '"${vq.quote}"',
              style: const TextStyle(
                color: AppColors.durTextPrimary,
                fontSize: 12,
                height: 1.5,
                fontStyle: FontStyle.italic,
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Text(
              '— ${vq.speaker}',
              style: TextStyle(
                color: AppColors.durGold.withAlpha(180),
                fontSize: 10,
                fontWeight: FontWeight.w600,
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
