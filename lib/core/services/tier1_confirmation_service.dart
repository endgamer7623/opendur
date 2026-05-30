import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'mode0_personality_service.dart';

// ────────────────────────────────────────────────────────────────────────────
// TUNABLES — adjust freely
// ────────────────────────────────────────────────────────────────────────────

/// Maps backend tool names to the action-type bucket in task_confirmations.json.
const _kToolToActionType = <String, String>{
  'launch_app':         'open_app',
  'focus_window':       'open_app',
  'maximize_window':    'open_app',
  'close_window':       'close_app',
  'kill_process':       'close_app',
  'play_on_spotify':    'play_song',
  'spotify_play':       'play_song',
  'open_url':           'search_web',
  'set_volume':         'system_change',
  'set_brightness':     'system_change',
  'set_mute':           'system_change',
  'mute_system':        'system_change',
  'unmute_system':      'system_change',
  'create_file':        'file_op',
  'delete_path':        'file_op',
  'move_path':          'file_op',
  'copy_path':          'file_op',
  'schedule_reminder':  'reminder_set',
};

// ────────────────────────────────────────────────────────────────────────────

/// Tier-1 offline confirmation service.
///
/// Loads task_confirmations.json once, then for every completed Mode 0
/// command selects a mood-colored confirmation string weighted-randomly from
/// the action-type × mood-band bucket.  No network, no LLM — always instant.
class Tier1ConfirmationService {
  Tier1ConfirmationService._();
  static final instance = Tier1ConfirmationService._();

  final _rng = Random();
  Map<String, dynamic>? _confirmations;

  // ── Public API ────────────────────────────────────────────────────────────

  /// Returns a mood-colored confirmation string for [actions].
  ///
  /// Template slots are filled from action inputs:
  ///   {app}    — app name from launch_app / close_window input
  ///   {song}   — track name from play_on_spotify input
  ///   {artist} — artist from play_on_spotify input
  ///   {level}  — formatted value from set_volume / set_brightness / set_mute
  ///   {query}  — URL or query from open_url input
  ///
  /// Falls back to generic_done if no recognised action type is found.
  Future<String> selectConfirmation({
    required List<Map<String, dynamic>> actions,
  }) async {
    await _ensureLoaded();
    if (_confirmations == null || actions.isEmpty) return '';

    // If any tool explicitly reported failure, return '' so _handleCommand falls
    // back to speaking result.reply — Claude's natural-language failure explanation.
    // This prevents a false-positive success line when nothing actually happened.
    // Note: launched:"unverified" (String) does NOT trigger this — it is handled
    // by the system-prompt instruction via Claude's reply instead.
    if (_anyActionFailed(actions)) return '';

    final actionType = dominantActionType(actions);
    final band = _readMoodBand();
    final slots = _extractSlots(actions);

    final text = _pickVariant(actionType, band) ?? _pickVariant('generic_done', band) ?? 'Done.';
    return _fillSlots(text, actionType, slots);
  }

  /// Returns true when any action in [actions] explicitly reported failure.
  bool _anyActionFailed(List<Map<String, dynamic>> actions) {
    for (final a in actions) {
      final result = (a['result'] as Map<String, dynamic>?) ?? {};
      if (result.containsKey('error')) return true;
      if (result['launched'] == false) return true;
      if (result['opened'] == false) return true;
    }
    return false;
  }

  /// Returns the dominant action type string for [actions].
  /// Exposed so MistralOpinionService can use it for domain-gating.
  String dominantActionType(List<Map<String, dynamic>> actions) {
    if (actions.isEmpty) return 'generic_done';
    // First recognised tool wins as the "dominant" action
    for (final action in actions) {
      final tool = (action['tool'] as String? ?? '').toLowerCase();
      final mapped = _kToolToActionType[tool];
      if (mapped != null) return mapped;
    }
    return 'generic_done';
  }

  // ── Internal ──────────────────────────────────────────────────────────────

  Future<void> _ensureLoaded() async {
    if (_confirmations != null) return;
    try {
      final jsonStr = await rootBundle.loadString('assets/task_confirmations.json');
      _confirmations = jsonDecode(jsonStr) as Map<String, dynamic>;
      debugPrint('✅ [Tier1] task_confirmations.json loaded');
    } catch (e) {
      debugPrint('⚠️ [Tier1] failed to load task_confirmations.json: $e');
      _confirmations = {};
    }
  }

  String? _pickVariant(String actionType, String band) {
    final bucket = _confirmations?[actionType];
    if (bucket == null) return null;

    final bandMap = bucket as Map<String, dynamic>;
    final variantsList = bandMap[band] as List<dynamic>?;
    if (variantsList == null || variantsList.isEmpty) {
      // fallback to neutral
      final neutral = bandMap['neutral'] as List<dynamic>?;
      if (neutral == null || neutral.isEmpty) return null;
      return _weightedPick(neutral)['text'] as String;
    }
    return _weightedPick(variantsList)['text'] as String;
  }

  Map<String, dynamic> _weightedPick(List<dynamic> variants) {
    final total = variants.fold<double>(
      0,
      (s, v) => s + ((v as Map<String, dynamic>)['weight'] as num).toDouble(),
    );
    var roll = _rng.nextDouble() * total;
    for (final v in variants) {
      roll -= ((v as Map<String, dynamic>)['weight'] as num).toDouble();
      if (roll <= 0) return v;
    }
    return variants.last as Map<String, dynamic>;
  }

  /// Extracts template slot values from the first relevant action's input.
  Map<String, String> _extractSlots(List<Map<String, dynamic>> actions) {
    final slots = <String, String>{};
    for (final action in actions) {
      final tool = (action['tool'] as String? ?? '').toLowerCase();
      final input = (action['input'] as Map<String, dynamic>?) ?? {};

      // App name
      if (slots['app'] == null) {
        final app = input['app_name'] as String?
            ?? input['window_title'] as String?
            ?? input['process_name'] as String?;
        if (app != null && app.isNotEmpty) slots['app'] = _titleCase(app);
      }

      // Song + artist from Spotify
      if (tool == 'play_on_spotify' || tool == 'spotify_play') {
        final track = input['track'] as String?
            ?? input['song'] as String?
            ?? input['title'] as String?;
        final artist = input['artist'] as String?;
        final query = input['query'] as String?;

        if (track != null && track.isNotEmpty) {
          slots['song'] = _titleCase(track);
        } else if (query != null && query.isNotEmpty) {
          slots['song'] = _titleCase(query);
          slots['artist'] = ''; // no artist split from raw query
        }
        if (artist != null && artist.isNotEmpty) {
          slots['artist'] = _titleCase(artist);
        }
      }

      // Volume / brightness / mute level
      if (tool == 'set_volume') {
        final level = input['level'] ?? input['volume'];
        if (level != null) slots['level'] = '$level%';
      }
      if (tool == 'set_brightness') {
        final level = input['level'] ?? input['brightness'];
        if (level != null) slots['level'] = '$level%';
      }
      if (tool == 'set_mute' || tool == 'mute_system') {
        final muted = input['mute'] as bool? ?? true;
        slots['level'] = muted ? 'Muted' : 'Unmuted';
      }
      if (tool == 'unmute_system') {
        slots['level'] = 'Unmuted';
      }

      // Search query / URL
      if (tool == 'open_url') {
        final url = input['url'] as String? ?? '';
        final q = _extractSearchQuery(url);
        slots['query'] = q.isNotEmpty ? q : (url.length > 40 ? '${url.substring(0, 40)}…' : url);
      }
    }
    return slots;
  }

  String _fillSlots(String text, String actionType, Map<String, String> slots) {
    var result = text;

    // Fill {song} and {artist} — handle missing artist gracefully
    final song = slots['song'] ?? '';
    final artist = slots['artist'] ?? '';

    if (result.contains('{song}') && result.contains('{artist}')) {
      if (song.isNotEmpty && artist.isNotEmpty) {
        result = result.replaceAll('{song}', song).replaceAll('{artist}', artist);
      } else if (song.isNotEmpty) {
        // Remove " by {artist}" clause if artist is empty
        result = result.replaceAll(' by {artist}', '').replaceAll('{song}', song);
      } else {
        // No song info — fall back to simpler text
        return 'Done.';
      }
    } else {
      if (song.isNotEmpty) result = result.replaceAll('{song}', song);
      if (artist.isNotEmpty) result = result.replaceAll('{artist}', artist);
    }

    final app = slots['app'] ?? '';
    if (result.contains('{app}')) {
      result = app.isNotEmpty ? result.replaceAll('{app}', app) : 'Done.';
    }

    final level = slots['level'] ?? '';
    if (result.contains('{level}')) {
      result = level.isNotEmpty ? result.replaceAll('{level}', level) : 'Done.';
    }

    final query = slots['query'] ?? '';
    if (result.contains('{query}')) {
      result = query.isNotEmpty ? result.replaceAll('{query}', query) : 'Done.';
    }

    return result.trim();
  }

  String _titleCase(String s) {
    if (s.isEmpty) return s;
    return s.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
  }

  String _extractSearchQuery(String url) {
    try {
      final uri = Uri.parse(url);
      final q = uri.queryParameters['q'] ?? uri.queryParameters['query'] ?? '';
      return q.replaceAll('+', ' ').replaceAll('%20', ' ');
    } catch (_) {
      return '';
    }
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
}
