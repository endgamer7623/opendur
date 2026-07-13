import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/mode0_personality_service.dart';
import 'package:opendur/core/services/voice_service.dart';

// ── Tunables ──────────────────────────────────────────────────────────────────

/// How often to re-poll the health endpoint.
const _kRefreshInterval = Duration(seconds: 30);

/// Delay before the launch announcement fires — gives TTS time to initialise.
const _kLaunchAnnouncementDelay = Duration(seconds: 3);

/// Dot diameter in logical pixels.
const _kDotSize = 6.0;

/// Horizontal gap between dots.
const _kDotGap = 5.0;

// ── API definition ────────────────────────────────────────────────────────────

/// Order and labels for the API dots (left → right).
const _kApis = [
  _Api('claude',     'Claude'),
  _Api('assemblyai', 'AssemblyAI'),
  _Api('mistral',    'Mistral'),
  _Api('openai',     'OpenAI'),
  _Api('elevenlabs', 'ElevenLabs'),
  _Api('ollama',     'Ollama'),
  _Api('firebase',   'Firebase'),
  _Api('spotify',    'Spotify'),
];

class _Api {
  final String key;
  final String label;
  const _Api(this.key, this.label);
}

// ── Launch announcement phrases (per mood band) ───────────────────────────────

const _kAllGreenPhrases = <String, List<String>>{
  'happy': [
    'APIs look good, sir. All green.',
    'Green. Systems nominal.',
    'All clear — everything is up.',
    'Steady as she goes — all green, sir.',
  ],
  'funny': [
    'Running like a clock. All green.',
    'Living the dream. APIs all green.',
    'Smooth. Golden. All systems go.',
    'Would you look at that — everything works.',
  ],
  'neutral': [
    'APIs healthy. We are good.',
    'Green across the board.',
    'Everything is up. Let us go.',
    'All systems operational.',
  ],
  'annoyed': [
    'All green. Don\'t make a big deal of it.',
    'They\'re up. Barely worth mentioning.',
    'Green. Yeah.',
    'All up. For now.',
  ],
  'lazy': [
    'Yeah... all green.',
    'Everything\'s up. Cool.',
    'Green. Whatever.',
    'Up. All of them.',
  ],
};

const _kFailPrefixes = <String, List<String>>{
  'happy':   ['One heads up —', 'Quick note —', 'Just so you know —'],
  'funny':   ['Heads up —', 'FYI, sir —', 'In other news —'],
  'neutral': ['Heads up —', 'Not all clear —', 'FYI, sir —'],
  'annoyed': ['Red alert —', 'Obviously —', 'As expected —'],
  'lazy':    ['So...', 'Right —', 'By the way —'],
};

const _kFailSuffixes = <String, List<String>>{
  'happy':   ['is having a moment.', 'needs attention.', 'isn\'t responding.'],
  'funny':   ['not a go.', 'offline.', 'doing their thing... badly.'],
  'neutral': ['not responding.', 'stalled.', 'are down.'],
  'annoyed': ['down. Again.', 'offline. Great.', 'not responding. Typical.'],
  'lazy':    ['down.', 'not up.', 'offline.'],
};

// ── Colour helper ─────────────────────────────────────────────────────────────

Color _dotColor(String? status) => switch (status) {
  'green'  => const Color(0xFF4CAF50),
  'yellow' => const Color(0xFFFFC107),
  'red'    => const Color(0xFFEF5350),
  _        => AppColors.durTextMuted,
};

// ── Widget ────────────────────────────────────────────────────────────────────

/// A row of small coloured dots below the clock/date showing API health.
///
/// green  = API active and configured
/// yellow = API has a quota issue or is degraded
/// red    = API key missing or service unreachable
///
/// On the first successful poll, DUR announces the status via TTS.
/// Polls GET /api/v1/health/apis every [_kRefreshInterval] after that.
class ApiStatusWidget extends StatefulWidget {
  const ApiStatusWidget({super.key});

  @override
  State<ApiStatusWidget> createState() => _ApiStatusWidgetState();
}

class _ApiStatusWidgetState extends State<ApiStatusWidget> {
  Map<String, String> _status = {};
  Timer? _timer;
  bool _launched = false;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(_kRefreshInterval, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final isFirstLoad = !_launched;
    if (isFirstLoad) _launched = true; // set immediately so retries don't re-announce

    try {
      final res = await ApiService.instance.get<Map<String, dynamic>>('/health/apis');
      final apis = (res.data?['apis'] as Map<String, dynamic>?) ?? {};
      final status = apis.map((k, v) => MapEntry(k, v as String));
      if (mounted) {
        setState(() => _status = status);
        if (isFirstLoad) _scheduleLaunchAnnouncement(status);
      }
    } catch (_) {
      // Backend unreachable — clear status so all dots go dim (unknown state).
      if (mounted) setState(() => _status = {});
    }
  }

  void _scheduleLaunchAnnouncement(Map<String, String> status) {
    Future.delayed(_kLaunchAnnouncementDelay, () {
      if (!mounted) return;
      final line = _buildLine(status);
      if (line.isNotEmpty) VoiceService.instance.speak(line);
    });
  }

  String _buildLine(Map<String, String> status) {
    final band = Mode0PersonalityService.instance.moodBand;
    final failing = status.entries
        .where((e) => e.value != 'green')
        .map((e) => e.key)
        .toList();

    if (failing.isEmpty) {
      final phrases = _kAllGreenPhrases[band] ?? _kAllGreenPhrases['neutral']!;
      return phrases[_rng.nextInt(phrases.length)];
    }

    // Name the failing APIs, joining naturally
    final names = failing.map(_displayName).toList();
    final nameStr = names.length == 1
        ? names[0]
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

    final prefixes = _kFailPrefixes[band] ?? _kFailPrefixes['neutral']!;
    final suffixes = _kFailSuffixes[band] ?? _kFailSuffixes['neutral']!;
    final prefix = prefixes[_rng.nextInt(prefixes.length)];
    final suffix = suffixes[_rng.nextInt(suffixes.length)];

    return '$prefix $nameStr $suffix';
  }

  String _displayName(String key) => switch (key) {
    'claude'     => 'Claude',
    'assemblyai' => 'AssemblyAI',
    'mistral'    => 'Mistral',
    'openai'     => 'OpenAI',
    'elevenlabs' => 'ElevenLabs',
    'ollama'     => 'Ollama',
    'firebase'   => 'Firebase',
    'spotify'    => 'Spotify',
    _            => key,
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: _kApis.map((api) {
        final color = _dotColor(_status[api.key]);
        return Tooltip(
          message: '${api.label}: ${_status[api.key] ?? 'checking…'}',
          waitDuration: const Duration(milliseconds: 400),
          child: Container(
            width: _kDotSize,
            height: _kDotSize,
            margin: const EdgeInsets.symmetric(horizontal: _kDotGap / 2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withAlpha(_status.isEmpty ? 80 : 220),
            ),
          ),
        );
      }).toList(),
    );
  }
}
