import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:win32/win32.dart';

import 'package:opendur/core/services/hive_service.dart';
import 'package:opendur/core/services/voice_service.dart';

// ────────────────────────────────────────────────────────────────────────────
// TUNABLE CONSTANTS — adjust freely without touching the logic below
// ────────────────────────────────────────────────────────────────────────────

/// Decay moves mood toward this value, not zero.
/// Keeps the assistant in mild-positive (neutral/funny) territory when idle.
const _moodRestingPoint = 10.0;

/// Mood delta when the user replies within [_replyWindow] after a remark.
const _moodOnReply = 8.0;

/// Mood delta when the user ignores a remark (gentler than reply reward
/// to avoid permanently drifting negative — ignoring is the default outcome).
const _moodOnIgnore = -3.0;

/// Mood units moved toward [_moodRestingPoint] per elapsed hour.
const _decayPerHour = 3.0;

/// Max proactive remarks spoken per calendar day.
const _dailyCap = 5;

/// Minimum wall-clock gap between two proactive remarks.
/// WARNING: short spacing + high [_speakProb] burns the daily cap within the
/// first hour, then goes silent all day. Keep spacing long and probability low.
const _minSpacing = Duration(minutes: 25);

/// How often the background timer wakes up to check whether to speak.
const _checkInterval = Duration(minutes: 5);

/// Probability of speaking on any given [_checkInterval] tick.
/// At 0.08 + 25-min spacing + cap 5: ~1–2 fires per 2-hour session.
/// Do NOT raise this without also raising [_minSpacing].
const _speakProb = 0.08;

/// How long after speaking to listen for a user reply before marking ignored.
const _replyWindow = Duration(seconds: 45);

/// Fraction of proactive turns that draw from on-topic categories
/// (project / interest) vs off-topic (random / dark_humor / sarcasm / dislike).
const _onTopicRatio = 0.70;

/// Max re-picks when a weighted pick resolves to an empty template string.
/// Prevents unresolvable {app}/{project} slots from wasting a speaking slot.
const _templateRetryMax = 3;

// Hive persistence keys (both on HiveService.prefs — Box<dynamic>)
const _moodPersistKey = 'p_mood_value';
const _moodTsKey = 'p_mood_ts';

// ────────────────────────────────────────────────────────────────────────────

/// Mood band thresholds (not const — easier to adjust without a rebuild).
const _happyMin = 50.0;
const _funnyMin = 15.0;
const _neutralMin = -14.0;
const _annoyedMin = -49.0;
// mood ≤ _annoyedMin → 'lazy'

// On-topic category set
const _onTopicCats = {'project', 'interest'};
const _offTopicCats = {'random', 'dark_humor', 'sarcasm', 'dislike'};

/// Mode 0 Proactive Personality Engine.
///
/// Fires spontaneous, mood-driven spoken remarks while the user is in
/// computer-control context (finance panel closed). Entirely offline — no LLM,
/// no network for line generation.
///
/// Usage (from UnifiedScreen):
///   initState  → Mode0PersonalityService.instance.start()
///   dispose    → Mode0PersonalityService.instance.stop()
///   _handleCommand → Mode0PersonalityService.instance.notifyInteraction()
///   build (ref.listen financePanelProvider) → setFinancePanelOpen(isOpen)
class Mode0PersonalityService {
  Mode0PersonalityService._();
  static final instance = Mode0PersonalityService._();

  // ── Public state (consumed by mood-bar widget via ValueListenableBuilder) ──

  /// Current mood in [-100, 100].  Positive = warmer/funnier.
  /// Mirrors BackgroundSensorService.isLightBackground in pattern.
  final mood = ValueNotifier<double>(0.0);

  /// Current mood band as a string: 'happy' | 'funny' | 'neutral' | 'annoyed' | 'lazy'.
  /// Read by Tier1ConfirmationService and MistralOpinionService so both tiers
  /// share the single mood value — no second state.
  String get moodBand => _moodBand();

  // ── Private state ───────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _lines = [];
  final _rng = Random();

  Timer? _checkTimer;
  Timer? _replyWindowTimer;

  bool _financePanelOpen = false;
  bool _awaitingReply = false;

  // Daily budget (in-memory; resets on new calendar date)
  int _todayCount = 0;
  String _todayDate = '';
  DateTime? _lastSpoke;

  // In-memory anchor for lazy decay (set from Hive on cold start,
  // then advanced after each decay application — not written to Hive itself).
  DateTime? _lastDecayTs;

  // ── Lifecycle ───────────────────────────────────────────────────────────────

  /// Call from UnifiedScreen.initState().
  /// Fire-and-forget async — same pattern as ComputerControlService.getSystemInfo().
  Future<void> start() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    await _loadMood();
    await _loadLines();
    _checkTimer?.cancel();
    _checkTimer = Timer.periodic(_checkInterval, (_) => _checkAndMaybeSpeak());
    debugPrint(
      '🎭 [Personality] started — mood=${mood.value.toStringAsFixed(1)} band=${_moodBand()}',
    );
  }

  /// Call from UnifiedScreen.dispose().
  void stop() {
    _checkTimer?.cancel();
    _checkTimer = null;
    _replyWindowTimer?.cancel();
    _replyWindowTimer = null;
    _persistMood();
    debugPrint('🎭 [Personality] stopped — mood persisted');
  }

  // ── External signals ────────────────────────────────────────────────────────

  /// Forwarded from ref.listen(financePanelProvider) in UnifiedScreen.build().
  /// Suppresses proactive remarks while the finance overlay is open.
  void setFinancePanelOpen(bool open) {
    _financePanelOpen = open;
  }

  /// Called at the top of UnifiedScreen._handleCommand() on every user utterance.
  /// If we were awaiting a reply, rewards the mood and cancels the ignore timer.
  void notifyInteraction() {
    _applyDecay();
    if (_awaitingReply) {
      _awaitingReply = false;
      _replyWindowTimer?.cancel();
      _replyWindowTimer = null;
      _adjustMood(_moodOnReply);
      debugPrint(
        '🎭 [Personality] reply received → mood=${mood.value.toStringAsFixed(1)}',
      );
      // HOOK: sentiment analysis — replace binary reply/ignore with sentiment score
      // from the user's reply text. Future signature: notifyInteraction(String text)
      // A _scoreSentiment(text) → double helper replaces the fixed _moodOnReply delta.
    }
    _persistMood();
  }

  // ── Core check loop ─────────────────────────────────────────────────────────

  Future<void> _checkAndMaybeSpeak() async {
    if (_financePanelOpen) return;
    if (_lines.isEmpty) return;

    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';

    if (_todayDate != today) {
      _todayDate = today;
      _todayCount = 0;
      _lastSpoke = null;
    }

    if (_todayCount >= _dailyCap) return;
    if (_lastSpoke != null && now.difference(_lastSpoke!) < _minSpacing) return;
    if (_rng.nextDouble() > _speakProb) return;

    final line = _pickLine();
    if (line == null || line.isEmpty) return;

    _todayCount++;
    _lastSpoke = now;

    debugPrint('🎭 [Personality] speaking: "$line"');
    await VoiceService.instance.speak(line);

    _awaitingReply = true;
    _replyWindowTimer?.cancel();
    _replyWindowTimer = Timer(_replyWindow, () {
      if (_awaitingReply) {
        _awaitingReply = false;
        _adjustMood(_moodOnIgnore);
        _persistMood();
        debugPrint(
          '🎭 [Personality] ignored → mood=${mood.value.toStringAsFixed(1)}',
        );
      }
    });
  }

  // ── Line picking ────────────────────────────────────────────────────────────

  String? _pickLine() {
    _applyDecay();
    final band = _moodBand();

    // Filter to lines eligible for current mood band
    var pool = _lines.where((l) {
      final moods = (l['moods'] as List).cast<String>();
      return moods.contains(band);
    }).toList();

    // Fallback: any neutral line if current band has no entries
    if (pool.isEmpty) {
      pool = _lines.where((l) {
        final moods = (l['moods'] as List).cast<String>();
        return moods.contains('neutral');
      }).toList();
    }

    if (pool.isEmpty) return null;

    // On-topic vs off-topic split
    final wantOnTopic = _rng.nextDouble() < _onTopicRatio;
    final preferred = wantOnTopic ? _onTopicCats : _offTopicCats;
    final topicFiltered = pool
        .where((l) => preferred.contains(l['category'] as String))
        .toList();
    if (topicFiltered.isNotEmpty) pool = topicFiltered;

    // Retry up to _templateRetryMax times on unresolvable template slots
    for (int attempt = 0; attempt < _templateRetryMax; attempt++) {
      final picked = _weightedPick(pool);
      if (picked == null) break;
      final rendered = _fillTemplate(picked['text'] as String);
      if (rendered.isNotEmpty) return rendered;
      // Slot unresolvable — remove this entry and try again
      pool = List.of(pool)..remove(picked);
      if (pool.isEmpty) break;
    }

    // All retries failed — pick any plain (non-templated) line from original pool
    final plain = pool
        .where((l) => !(l['text'] as String).contains('{'))
        .toList();
    if (plain.isEmpty) return null;
    return (_weightedPick(plain) ?? plain.first)['text'] as String;
  }

  Map<String, dynamic>? _weightedPick(List<Map<String, dynamic>> pool) {
    if (pool.isEmpty) return null;
    final total = pool.fold<double>(
      0,
      (s, l) => s + (l['weight'] as num).toDouble(),
    );
    var roll = _rng.nextDouble() * total;
    for (final l in pool) {
      roll -= (l['weight'] as num).toDouble();
      if (roll <= 0) return l;
    }
    return pool.last;
  }

  // ── Template slot filling ───────────────────────────────────────────────────

  /// Returns the rendered line, or '' if a slot cannot be resolved
  /// (causing _pickLine to retry with a different entry).
  String _fillTemplate(String text) {
    if (text.contains('{app}')) {
      final title = _getActiveWindowTitle();
      if (title.isEmpty || title.toLowerCase().contains('dur')) return '';
      return text.replaceAll('{app}', title);
    }

    if (text.contains('{project}')) {
      final title = _getActiveWindowTitle();
      final project = _extractProject(title);
      if (project == null) return '';
      return text.replaceAll('{project}', project);
    }

    return text;
  }

  String? _extractProject(String windowTitle) {
    if (windowTitle.isEmpty) return null;
    final lower = windowTitle.toLowerCase();
    // Direct match for this project
    if (lower.contains('opendur') || lower.contains('open_dur'))
      return 'OpenDur';
    // VS Code / JetBrains pattern: "filename — folder — Editor"
    final parts = windowTitle
        .split(RegExp(r'[—\-]'))
        .map((s) => s.trim())
        .toList();
    if (parts.length >= 2) {
      for (int i = parts.length - 1; i >= 0; i--) {
        final p = parts[i];
        if (p.isNotEmpty && !_isEditorName(p) && p.length < 40) {
          return _toTitleCase(p);
        }
      }
    }
    return null;
  }

  static const _editorKeywords = [
    'visual studio',
    'vscode',
    'android studio',
    'intellij',
    'fleet',
    'notepad',
    'sublime',
    'atom',
    'cursor',
  ];

  bool _isEditorName(String s) {
    final lower = s.toLowerCase();
    return _editorKeywords.any((k) => lower.contains(k));
  }

  String _toTitleCase(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ── Win32 FFI — active window title ────────────────────────────────────────
  // Mirrors BackgroundSensorService._sample() pattern:
  //   calloc → Win32 call → finally { calloc.free } — no allocation leak.

  String _getActiveWindowTitle() {
    if (defaultTargetPlatform != TargetPlatform.windows) return '';
    Pointer<Uint16>? buf;
    try {
      final hwnd = GetForegroundWindow();
      if (hwnd == 0) return ''; // no foreground window (lock screen / desktop)

      const bufLen = 256;
      buf = calloc<Uint16>(bufLen);
      final charsCopied = GetWindowText(hwnd, buf.cast<Utf16>(), bufLen);
      return charsCopied > 0 ? buf.cast<Utf16>().toDartString() : '';
    } catch (e) {
      debugPrint('🎭 [Personality] _getActiveWindowTitle error: $e');
      return '';
    } finally {
      if (buf != null)
        calloc.free(buf); // always runs — no leak on early return
    }
  }

  // ── Mood arithmetic ─────────────────────────────────────────────────────────

  String _moodBand() {
    final v = mood.value;
    if (v >= _happyMin) return 'happy';
    if (v >= _funnyMin) return 'funny';
    if (v >= _neutralMin) return 'neutral';
    if (v >= _annoyedMin) return 'annoyed';
    return 'lazy';
  }

  void _adjustMood(double delta) {
    mood.value = (mood.value + delta).clamp(-100.0, 100.0);
    final band = _moodBand();
    const bandEmoji = {
      'happy': '😄',
      'funny': '😏',
      'neutral': '😐',
      'annoyed': '😒',
      'lazy': '😴',
    };
    final emoji = bandEmoji[band]!;
    final arrow = delta >= 0 ? '▲' : '▼';
    final val = mood.value;
    debugPrint(
      '$emoji [Mood] $band  ${val >= 0 ? '+' : ''}${val.toStringAsFixed(1)}'
      '  $arrow${delta.abs().toStringAsFixed(1)}'
      '  ${_moodBar(val)}',
    );
  }

  String _moodBar(double value) {
    const width = 10;
    final filled = ((value + 100) / 200 * width).round().clamp(0, width);
    return '[${('█' * filled).padRight(width, '░')}]';
  }

  /// Moves mood toward [_moodRestingPoint] based on elapsed time since
  /// [_lastDecayTs]. Uses an in-memory anchor to avoid re-counting elapsed time
  /// across multiple calls within the same session.
  void _applyDecay() {
    final anchor = _lastDecayTs;
    if (anchor == null) return;
    final hours = DateTime.now().difference(anchor).inSeconds / 3600.0;
    if (hours <= 0) return;
    final decay = (hours * _decayPerHour).clamp(0.0, 100.0);
    final v = mood.value;
    if (v > _moodRestingPoint) {
      mood.value = (v - decay).clamp(_moodRestingPoint, 100.0);
    } else if (v < _moodRestingPoint) {
      mood.value = (v + decay).clamp(-100.0, _moodRestingPoint);
    }
    _lastDecayTs = DateTime.now(); // advance anchor — no double-counting
  }

  // ── Persistence ─────────────────────────────────────────────────────────────

  void _persistMood() {
    HiveService.prefs.put(_moodPersistKey, mood.value);
    HiveService.prefs.put(_moodTsKey, DateTime.now().toIso8601String());
  }

  /// Cold-start load: reads persisted value + timestamp from Hive, applies
  /// full elapsed decay since last persist (may be days), and logs the result.
  Future<void> _loadMood() async {
    final raw = HiveService.prefs.get(
      _moodPersistKey,
      defaultValue: _moodRestingPoint,
    );
    mood.value = (raw as num).toDouble().clamp(-100.0, 100.0);

    final tsRaw = HiveService.prefs.get(_moodTsKey, defaultValue: '') as String;
    final persisted = tsRaw.isNotEmpty ? DateTime.tryParse(tsRaw) : null;

    if (persisted != null) {
      _lastDecayTs =
          persisted; // anchor = timestamp of last persist (may be old)
      final hours = DateTime.now().difference(persisted).inSeconds / 3600.0;
      final moodBefore = mood.value;
      _applyDecay(); // applies full elapsed duration toward resting point
      debugPrint(
        '🎭 [Personality] loaded mood=${mood.value.toStringAsFixed(1)} '
        '(decayed ${(moodBefore - mood.value).abs().toStringAsFixed(1)} '
        'over ${hours.toStringAsFixed(1)}h since last seen)',
      );
    } else {
      // First run — initialise to resting point
      mood.value = _moodRestingPoint;
      _lastDecayTs = DateTime.now();
      _persistMood();
      debugPrint(
        '🎭 [Personality] first run — mood initialised to $_moodRestingPoint',
      );
    }
  }

  // ── Asset loading ───────────────────────────────────────────────────────────

  Future<void> _loadLines() async {
    try {
      final jsonStr = await rootBundle.loadString(
        'assets/personality_lines.json',
      );
      final list = jsonDecode(jsonStr) as List<dynamic>;
      _lines = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      debugPrint('🎭 [Personality] loaded ${_lines.length} lines');
    } catch (e) {
      debugPrint('🎭 [Personality] failed to load personality_lines.json: $e');
      _lines = [];
    }
  }

  // HOOK: energy axis — add a second ValueNotifier<double> energy (-100…+100)
  // governing active vs passive line selection (eager/quick vs slow/laconic).
  // High energy → shorter punchier lines; low energy → drawn-out or minimal lines.
  // Paired change: add an "energy" column to personality_lines.json and filter here.
}
