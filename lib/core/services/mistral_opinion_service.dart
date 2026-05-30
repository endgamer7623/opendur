import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/mode0_personality_service.dart';
import 'package:opendur/core/services/tier1_confirmation_service.dart';

// ────────────────────────────────────────────────────────────────────────────
// FEATURE TOGGLE
// ────────────────────────────────────────────────────────────────────────────

/// Set to false to disable Tier 2 entirely — Tier-1 confirmation still runs.
/// ENABLE_OPINION_LAYER is also enforced server-side via settings.enable_opinion_layer.
const kEnableOpinionLayer = true;

// ────────────────────────────────────────────────────────────────────────────
// TUNABLES — named constants so cadence can be adjusted after TTS testing
// ────────────────────────────────────────────────────────────────────────────

/// Minimum commands between unprompted Type-C topic opinions.
/// Type A (explicit disagree) and Type B (opinion request) BYPASS this.
const kTypeCCooldownCommands = 3;

/// Total Flutter-side timeout from firing the HTTP request.
/// The backend enforces its own 4s Mistral timeout; this is the outer guard.
const kTier2TotalTimeout = Duration(seconds: 5);

/// After Tier-1 TTS completes, how many milliseconds to wait for Tier-2
/// before silently dropping. Prevents a very delayed opinion appearing
/// seconds after the confirmation.
const kPostT1GraceMs = 500;

/// Minimum word count in user message for Type-C triggers to fire.
/// Prevents one-word commands ("play", "open") from triggering topic detection.
const kTypeCMinWords = 4;

// ────────────────────────────────────────────────────────────────────────────
// TRIGGER KEYWORDS
// ────────────────────────────────────────────────────────────────────────────

/// Type A — explicit disagreement. Multi-word phrases; substring match is safe.
/// Short ambiguous words ("no", "actually") are intentionally excluded.
const _kDisagreementKeywords = [
  "you're wrong",
  "youre wrong",
  "that's wrong",
  "thats wrong",
  "wrong about",
  "i disagree",
  "disagree with",
  "i don't think so",
  "i dont think so",
  "not true",
  "doubt it",
  "no it's not",
  "no its not",
  "better than",
  "worse than",
];

/// Type B — explicit opinion request.
const _kOpinionRequestKeywords = [
  "what do you think",
  "your opinion",
  "do you like",
  "do you prefer",
  "what's your take",
  "whats your take",
  "do you agree",
  "opinion on",
  "thoughts on",
  "which is better",
  "which do you prefer",
];

// ────────────────────────────────────────────────────────────────────────────

/// Tier-2 opinion service.
///
/// Detects when to fire an opinion (Types A/B/C), calls the backend
/// POST /assistant/opinion endpoint (Mistral Medium), and returns the
/// spoken opinion within the allotted time budget.
///
/// Contract for callers (_handleCommand in UnifiedScreen):
///   1. Call [getOpinion] BEFORE awaiting Tier-1 TTS — fires the HTTP request early.
///   2. After Tier-1 TTS completes, await the returned Future with a short grace:
///        final opinion = await tier2Future.timeout(
///          const Duration(milliseconds: kPostT1GraceMs), onTimeout: () => null);
///   3. If non-null and non-empty, speak it. Otherwise stay silent.
///
/// Task execution is NEVER blocked — this service only appends after completion.
class MistralOpinionService {
  MistralOpinionService._();
  static final instance = MistralOpinionService._();

  // ── State ─────────────────────────────────────────────────────────────────

  // Type-C cooldown counter — starts at cap so the first eligible command
  // can fire immediately.
  int _commandsSinceLastTypeC = kTypeCCooldownCommands;

  // Rolling buffer of last 2 Tier-2 exchanges (user message + opinion given).
  // Passed to the backend so Mistral doesn't contradict itself between turns.
  // # HOOK: extend to richer per-topic memory here when needed.
  final List<Map<String, String>> _recentExchanges = [];

  // Beliefs loaded once from assets and cached in memory.
  Map<String, dynamic>? _beliefs;
  bool _beliefsLoaded = false;

  // ── Public API ────────────────────────────────────────────────────────────

  /// Returns a `Future<String?>` that resolves to the opinion text, or null if:
  ///   - Opinion layer is disabled
  ///   - No trigger fired for this message/action combo
  ///   - Backend timed out (>= kTier2TotalTimeout) or returned empty
  ///
  /// The Future always completes (never hangs) thanks to the internal timeout.
  Future<String?> getOpinion({
    required String userMessage,
    required List<Map<String, dynamic>> actions,
  }) async {
    if (!kEnableOpinionLayer) return null;

    await _ensureBeliefsLoaded();

    final lower = userMessage.toLowerCase();
    final actionType = Tier1ConfirmationService.instance.dominantActionType(
      actions,
    );

    // ── Trigger detection ─────────────────────────────────────────────────
    String? triggerType;

    if (_hasDisagreementKeyword(lower)) {
      triggerType = 'typeA'; // always fires — bypasses cooldown
    } else if (_hasOpinionRequestKeyword(lower)) {
      triggerType = 'typeB'; // always fires — bypasses cooldown
    } else if (_commandsSinceLastTypeC >= kTypeCCooldownCommands) {
      final topic = _detectTypeCTopic(lower, actionType);
      if (topic != null) {
        triggerType = 'typeC';
        _commandsSinceLastTypeC = 0; // reset cooldown
      }
    }

    // Increment Type-C counter on every call (A/B don't reset it, just bypass it)
    if (triggerType != 'typeC') _commandsSinceLastTypeC++;

    if (triggerType == null) return null;

    // ── HTTP call to backend ─────────────────────────────────────────────
    final moodBand = _readMoodBand();
    try {
      final res = await ApiService.instance
          .post<Map<String, dynamic>>(
            '/assistant/opinion',
            data: {
              'user_message': userMessage,
              'mood_band': moodBand,
              'action_type': actionType,
              'trigger_type': triggerType,
              'recent_exchange': _recentExchanges.take(2).toList(),
            },
          )
          .timeout(
            kTier2TotalTimeout,
            onTimeout: () => throw TimeoutException('Tier-2 timeout'),
          );

      final opinion = res.data?['opinion'] as String? ?? '';
      if (opinion.isNotEmpty) {
        _recentExchanges.add({'user': userMessage, 'opinion': opinion});
        if (_recentExchanges.length > 2) _recentExchanges.removeAt(0);
      }

      debugPrint(
        '🎭 [Tier2] $triggerType/$moodBand → "${opinion.isEmpty ? "(no opinion)" : opinion.substring(0, opinion.length.clamp(0, 60))}"',
      );
      return opinion.isEmpty ? null : opinion;
    } on TimeoutException {
      debugPrint('🎭 [Tier2] timeout ($moodBand/$actionType) — silent drop');
      return null;
    } catch (e) {
      debugPrint('🎭 [Tier2] error: $e');
      return null;
    }
  }

  // ── Trigger helpers ───────────────────────────────────────────────────────

  bool _hasDisagreementKeyword(String lower) =>
      _kDisagreementKeywords.any((kw) => lower.contains(kw));

  bool _hasOpinionRequestKeyword(String lower) =>
      _kOpinionRequestKeywords.any((kw) => lower.contains(kw));

  String? _detectTypeCTopic(String lower, String actionType) {
    // Reject very short messages — avoids false positives on brief commands
    final wordCount = lower.trim().split(RegExp(r'\s+')).length;
    if (wordCount < kTypeCMinWords) return null;

    // system_change, file_op, reminder_set never fire Type-C opinions
    const noOpinionActions = {'system_change', 'file_op', 'reminder_set'};
    if (noOpinionActions.contains(actionType)) return null;

    final beliefs = _beliefs;
    if (beliefs == null) return null;

    for (final op in beliefs['opinions'] as List<dynamic>) {
      final opMap = op as Map<String, dynamic>;
      if (!(opMap['will_argue'] as bool? ?? false)) continue;

      final topic = opMap['topic'] as String;
      final triggers = (opMap['triggers'] as List<dynamic>).cast<String>();

      if (!triggers.any((t) => lower.contains(t))) continue;
      if (!_isRelevantDomain(topic, actionType)) continue;

      return topic;
    }
    return null;
  }

  /// Domain-gating for Type-C: prevents opinions firing on irrelevant actions.
  /// Example: Digga D beliefs only fire on play_song, not set_volume.
  bool _isRelevantDomain(String topic, String actionType) {
    if (topic.startsWith('uk_rap')) {
      return actionType == 'play_song' || actionType == 'generic_done';
    }
    if (topic.startsWith('cars')) {
      return actionType == 'search_web' ||
          actionType == 'open_app' ||
          actionType == 'generic_done';
    }
    if (topic == 'forex_scalping') {
      return actionType == 'search_web' || actionType == 'generic_done';
    }
    if (topic == 'fast_food' || topic == 'fast_food_uganda') {
      return actionType == 'open_app' || actionType == 'generic_done';
    }
    if (topic == 'football_city') {
      return actionType == 'search_web' || actionType == 'generic_done';
    }
    // Default: only on generic conversation / web search
    return actionType == 'generic_done' || actionType == 'search_web';
  }

  // Derives the mood band from the public mood.value field so this service
  // has no dependency on any getter added to Mode0PersonalityService.
  // Thresholds mirror the private constants in mode0_personality_service.dart.
  String _readMoodBand() {
    final v = Mode0PersonalityService.instance.mood.value;
    if (v >= 50.0) return 'happy';
    if (v >= 15.0) return 'funny';
    if (v >= -14.0) return 'neutral';
    if (v >= -49.0) return 'annoyed';
    return 'lazy';
  }

  // ── Asset loading ─────────────────────────────────────────────────────────

  Future<void> _ensureBeliefsLoaded() async {
    if (_beliefsLoaded) return;
    _beliefsLoaded = true; // set early to prevent concurrent loads
    try {
      final jsonStr = await rootBundle.loadString(
        'assets/persona_beliefs.json',
      );
      _beliefs = jsonDecode(jsonStr) as Map<String, dynamic>;
      debugPrint(
        '🎭 [Tier2] beliefs loaded (${(_beliefs!['opinions'] as List).length} opinions)',
      );
    } catch (e) {
      debugPrint('🎭 [Tier2] failed to load beliefs: $e');
      _beliefs = null;
    }
  }
}
