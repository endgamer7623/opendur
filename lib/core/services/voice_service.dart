import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/hive_service.dart';
import 'package:opendur/core/services/mode0_personality_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class VoiceService {
  VoiceService._();
  static final VoiceService instance = VoiceService._();

  // ── Listening on/off toggle (persisted to Hive — survives app restart) ────
  static const _listeningEnabledKey = 'voice_listening_enabled';

  static bool get listeningEnabled =>
      HiveService.prefs.get(_listeningEnabledKey, defaultValue: true) as bool;

  static set listeningEnabled(bool value) =>
      HiveService.prefs.put(_listeningEnabledKey, value);

  /// Toggle the persisted flag and, if turning listening off while a session
  /// is active, stop it immediately rather than waiting for it to wind down.
  Future<void> setListeningEnabled(bool value) async {
    listeningEnabled = value;
    if (!value && _isListening) await stopListening();
  }

  final _tts = FlutterTts();
  final _recorder = AudioRecorder();
  AudioPlayer? _audioPlayer; // plays Google TTS WAV audio

  bool _ttsReady = false;
  // Whether the native flutter_tts engine has an utterance in flight — Google
  // Cloud TTS (via audioplayers) handles most speech, so flutter_tts is often
  // never actually invoked. Its Windows plugin crashes if stop() is called
  // while it was never asked to speak, so stopSpeaking() only touches it
  // when this is true.
  bool _nativeTtsSpeaking = false;

  // ── Listening session state ───────────────────────────────────────────────
  bool _isListening = false;
  bool _isTranscribing = false;
  bool _isRestarting = false;

  void Function(String, bool)? _onResult;
  VoidCallback? _onComplete;
  void Function(double)? _onSoundLevel;

  StreamSubscription<Amplitude>? _amplitudeSub;
  Timer? _listenForTimer;

  // ── Voice Activity Detection state ───────────────────────────────────────
  bool _hasSpeech = false;
  DateTime? _speechStart;
  Timer? _silenceTimer;
  Timer? _maxRecordingTimer;
  Timer? _maxSpeechTimer;

  // Silence 1s after speech ends → trigger transcription.
  // Speech shorter than 400ms is ignored (pops, clicks, background bumps).
  // _maxSpeechTimer fires 5s after speech starts if silence is never detected
  // (background noise above threshold keeps _hasSpeech=true indefinitely).
  // _maxRecordingTimer is a last-resort cap on total recording length.
  static const double _speechThresholdDb = -33.0;
  static const int _silenceMs = 1000;
  static const int _minSpeechMs = 400;
  static const int _maxSpeechMs = 5000;
  static const int _maxRecordingMs = 5000;

  // ── Finance panel command detection ──────────────────────────────────────
  final _financePanelCtrl = StreamController<bool>.broadcast();

  /// Emits true to open the finance panel, false to close it.
  Stream<bool> get financePanelStream => _financePanelCtrl.stream;

  /// Programmatically open/close the finance panel through the same channel the
  /// voice commands use, so UnifiedScreen runs its animated transition.
  void setFinancePanel(bool open) => _financePanelCtrl.add(open);

  static const _showFinancePhrases = [
    'finances', // any utterance containing this word opens the panel
    'finance',
    'financial',
  ];

  static const _hideFinancePhrases = [
    'close finances',
    'hide finances',
    'close finance',
    'hide finance',
    'go back',
    'dismiss',
  ];

  /// Returns true (open), false (close), or null (not a finance command).
  bool? _checkFinanceCommand(String text) {
    final t = text.toLowerCase().trim();
    if (_showFinancePhrases.any((p) => t.contains(p))) return true;
    // "close" alone is an exact-match close command — avoid consuming
    // generic utterances like "close that window".
    if (t == 'close') return false;
    if (_hideFinancePhrases.any((p) => t.contains(p))) return false;
    return null;
  }

  // ── TTS ───────────────────────────────────────────────────────────────────

  static const _ttsBandVoice = {
    'happy': {'pitch': 1.10, 'rate': 0.52},
    'funny': {'pitch': 1.05, 'rate': 0.50},
    'neutral': {'pitch': 1.00, 'rate': 0.50},
    'annoyed': {'pitch': 0.95, 'rate': 0.48},
    'lazy': {'pitch': 0.90, 'rate': 0.42},
  };

  Future<void> initTts() async {
    if (_ttsReady) return;

    if (Platform.isAndroid) {
      await _tts.setEngine('com.google.android.tts');
    }

    await _tts.setLanguage('en-GB');
    await _tts.setSpeechRate(0.68);
    await _tts.setVolume(1.0);
    await _tts.setPitch(0.8);
    await _tts.awaitSpeakCompletion(true);

    await _selectJarvisVoice();

    _ttsReady = true;
  }

  Future<void> _selectJarvisVoice() async {
    try {
      final raw = await _tts.getVoices as List?;
      if (raw == null) return;
      final voices = raw.cast<Map>();

      const preferred = [
        'en-gb-x-gba-network',
        'en-gb-x-gbb-network',
        'en-gb-x-gbc-network',
        'en-gb-x-gbd-network',
        'en-gb-x-gbe-network',
      ];

      Map? pick;

      for (final name in preferred) {
        final match = voices.where((v) => v['name'] == name).toList();
        if (match.isNotEmpty) {
          pick = match.first;
          break;
        }
      }

      pick ??=
          voices
              .where((v) {
                final n = (v['name'] as String? ?? '').toLowerCase();
                return n.contains('en-gb') && n.contains('network');
              })
              .toList()
              .isNotEmpty
          ? voices.firstWhere((v) {
              final n = (v['name'] as String? ?? '').toLowerCase();
              return n.contains('en-gb') && n.contains('network');
            })
          : null;

      pick ??=
          voices
              .where((v) {
                final n = (v['name'] as String? ?? '').toLowerCase();
                return n.contains('en-gb');
              })
              .toList()
              .isNotEmpty
          ? voices.firstWhere((v) {
              final n = (v['name'] as String? ?? '').toLowerCase();
              return n.contains('en-gb');
            })
          : null;

      if (pick != null) {
        await _tts.setVoice({
          'name': pick['name'] as String,
          'locale': (pick['locale'] as String?) ?? 'en-GB',
        });
      }
    } catch (_) {}
  }

  /// Speak text — Google Gemini TTS (Achernar) when quota allows,
  /// flutter_tts as fallback.
  /// Awaits until playback is fully complete before calling [onComplete].
  Future<void> speak(String text, {VoidCallback? onComplete}) async {
    final clean = _stripMarkdown(text);
    if (clean.isEmpty) {
      onComplete?.call();
      return;
    }

    final band = Mode0PersonalityService.instance.moodBand;

    // ── Try Google TTS (Achernar) via backend ─────────────────────────────
    try {
      final response = await ApiService.instance.post<Map<String, dynamic>>(
        '/tts/speak',
        data: {'text': clean, 'mood_band': band},
      );
      final data = response.data;
      if (data != null && data['use_local'] == false) {
        final b64 = data['audio_base64'] as String? ?? '';
        final fmt = data['audio_format'] as String? ?? 'wav';
        if (b64.isNotEmpty) {
          await _playCloudAudio(
            base64Decode(b64),
            format: fmt,
            fallbackText: clean,
          );
          onComplete?.call();
          return;
        }
      }
    } catch (e) {
      debugPrint(
        '🔊 [VoiceService] Google TTS unavailable ($e) — using local TTS',
      );
    }

    // ── Fallback: flutter_tts ─────────────────────────────────────────────
    // awaitSpeakCompletion(true) is set in initTts(), so await speak() blocks
    // until the TTS engine finishes — making onComplete reliably fire here.
    if (!_ttsReady) await initTts();
    final voice = _ttsBandVoice[band] ?? _ttsBandVoice['neutral']!;
    await _tts.setPitch(voice['pitch']!);
    await _tts.setSpeechRate(
      voice['rate']!,
    ); // TODO: tune per-platform (iOS vs Android scale setSpeechRate differently)
    _nativeTtsSpeaking = true;
    try {
      await _tts.speak(clean);
    } finally {
      _nativeTtsSpeaking = false;
    }
    onComplete?.call();
  }

  /// Write cloud audio bytes to a temp file and play via audioplayers.
  /// [format] is "wav" (Google) or "mp3" (ElevenLabs).
  /// Awaits until playback completes (or 60s timeout).
  /// Falls back to flutter_tts using [fallbackText] if playback fails.
  Future<void> _playCloudAudio(
    List<int> audio, {
    String format = 'wav',
    String fallbackText = '',
  }) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/dur_tts_${DateTime.now().millisecondsSinceEpoch}.$format',
      );
      await file.writeAsBytes(audio);

      await _audioPlayer?.stop();
      _audioPlayer?.dispose();
      _audioPlayer = AudioPlayer();

      final completer = Completer<void>();
      _audioPlayer!.onPlayerComplete.listen((_) {
        if (!completer.isCompleted) completer.complete();
      });
      await _audioPlayer!.play(DeviceFileSource(file.path));
      await completer.future.timeout(
        const Duration(seconds: 60),
        onTimeout: () {},
      );
    } catch (e) {
      debugPrint(
        '🔊 [VoiceService] Audio playback error ($e) — using local TTS',
      );
      if (fallbackText.isNotEmpty) {
        if (!_ttsReady) await initTts();
        _nativeTtsSpeaking = true;
        try {
          await _tts.speak(fallbackText);
        } finally {
          _nativeTtsSpeaking = false;
        }
      }
    }
  }

  Future<void> stopSpeaking() async {
    await _audioPlayer?.stop();
    // Only call into the native flutter_tts engine when it actually has an
    // utterance in flight. Most speech goes through Google Cloud TTS
    // (_playCloudAudio) instead, so flutter_tts is frequently never used at
    // all — its Windows plugin crashes if stop() is called on an engine that
    // was never asked to speak.
    if (_ttsReady && _nativeTtsSpeaking) {
      try {
        await _tts.stop();
      } catch (e) {
        debugPrint('🔊 [VoiceService] Error stopping TTS: $e');
      } finally {
        _nativeTtsSpeaking = false;
      }
    }
  }

  // ── STT: record (WASAPI/AAUDIO) + OpenAI Whisper via backend ─────────────
  //
  // Flow: record audio → detect speech+silence via amplitude → send WAV to
  // /transcribe/audio → AssemblyAI returns text → fire onResult → restart.
  // onComplete only fires when stopListening() is called explicitly (not on
  // silence), so callers don't need to manage restart cycles.

  Future<bool> listen({
    required void Function(String text, bool isFinal) onResult,
    VoidCallback? onComplete,
    void Function(double level)? onSoundLevel,
    Duration listenFor = const Duration(minutes: 5),
    Duration pauseFor = const Duration(seconds: 30), // kept for API compat
  }) async {
    if (_isListening) {
      debugPrint(
        '🎙️ [VoiceService] Already listening — ignoring duplicate call',
      );
      return true;
    }

    if (!listeningEnabled) {
      debugPrint('🎙️ [VoiceService] listen() blocked — listening disabled by user');
      return false;
    }

    bool hasPermission = true;
    try {
      hasPermission = await _recorder.hasPermission();
    } catch (e) {
      debugPrint('🎙️ [VoiceService] Permission check error: $e');
    }
    if (!hasPermission) {
      debugPrint(
        '🎙️ [VoiceService] ⚠️ Microphone permission denied. '
        'Check Windows Settings → Privacy & Security → Microphone.',
      );
      return false;
    }

    _onResult = onResult;
    _onComplete = onComplete;
    _onSoundLevel = onSoundLevel;
    _isListening = true;
    _hasSpeech = false;
    _speechStart = null;
    _silenceTimer?.cancel();
    _silenceTimer = null;

    // Subscribe to amplitude once for the lifetime of this VoiceService.
    // onAmplitudeChanged returns a single-subscription StreamController stream
    // that cannot be re-subscribed after cancellation. Keep the subscription
    // alive; _handleAmplitude guards with `if (!_isListening) return` and the
    // record package timer self-stops when the recorder is not running.
    if (_amplitudeSub == null) {
      _amplitudeSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen(
            _handleAmplitude,
            onError: (e) =>
                debugPrint('🎙️ [VoiceService] Amplitude error: $e'),
          );
    }

    final started = await _startRecording();
    if (!started) {
      _isListening = false;
      return false;
    }

    _listenForTimer?.cancel();
    _listenForTimer = Timer(listenFor, () {
      debugPrint('🎙️ [VoiceService] listenFor timeout — stopping');
      stopListening();
    });

    debugPrint('🎙️ [VoiceService] listen() — continuous Whisper mode active');
    return true;
  }

  Future<bool> _startRecording() async {
    try {
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/dur_${DateTime.now().millisecondsSinceEpoch}.wav';

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );

      debugPrint('🎙️ [VoiceService] Recording started → $path');
      _maxRecordingTimer?.cancel();
      _maxRecordingTimer = Timer(
        const Duration(milliseconds: _maxRecordingMs),
        () {
          if (_isListening && !_isTranscribing) {
            debugPrint(
              '🎙️ [VoiceService] Max ${_maxRecordingMs}ms reached — forcing transcription',
            );
            _triggerTranscription();
          }
        },
      );
      return true;
    } catch (e) {
      debugPrint('🎙️ [VoiceService] ❌ Failed to start recording: $e');
      return false;
    }
  }

  void _handleAmplitude(Amplitude amp) {
    if (!_isListening) return;

    final level = amp.current; // dBFS: -160 (silence) → 0 (max)
    // Normalise to 0.0–1.0 for the visualiser (−60 dB floor is plenty)
    final normalised = ((level + 60) / 60).clamp(0.0, 1.0);
    _onSoundLevel?.call(normalised);

    if (level > _speechThresholdDb) {
      _silenceTimer?.cancel();
      _silenceTimer = null;
      if (!_hasSpeech) {
        _hasSpeech = true;
        _speechStart = DateTime.now();
        debugPrint(
          '🎙️ [VoiceService] Speech start (${level.toStringAsFixed(1)} dBFS)',
        );
        // If silence is never detected (noisy room), force transcription after
        // _maxSpeechMs so we don't record indefinitely.
        _maxSpeechTimer?.cancel();
        _maxSpeechTimer = Timer(const Duration(milliseconds: _maxSpeechMs), () {
          if (_isListening && !_isTranscribing && _silenceTimer == null) {
            debugPrint(
              '🎙️ [VoiceService] Max speech ${_maxSpeechMs}ms — forcing transcription',
            );
            _triggerTranscription();
          }
        });
      }
    } else if (_hasSpeech && _silenceTimer == null) {
      final duration = DateTime.now().difference(_speechStart!).inMilliseconds;
      if (duration >= _minSpeechMs) {
        debugPrint(
          '🎙️ [VoiceService] Silence after ${duration}ms speech — will transcribe in ${_silenceMs}ms',
        );
        _silenceTimer = Timer(
          Duration(milliseconds: _silenceMs),
          _triggerTranscription,
        );
      } else {
        // Too short — probably a click or background noise, reset
        _hasSpeech = false;
        _speechStart = null;
      }
    }
  }

  Future<void> _triggerTranscription() async {
    if (!_isListening || _isTranscribing) return;

    _silenceTimer = null;
    _maxRecordingTimer?.cancel();
    _maxRecordingTimer = null;
    _maxSpeechTimer?.cancel();
    _maxSpeechTimer = null;
    _hasSpeech = false;
    _isTranscribing = true;

    debugPrint(
      '🎙️ [VoiceService] Utterance end — stopping recording for Whisper',
    );

    _onSoundLevel?.call(0.0); // drop bars to zero during transcription

    String? path;
    try {
      path = await _recorder.stop();
    } catch (e) {
      debugPrint('🎙️ [VoiceService] ❌ recorder.stop() failed: $e');
      _isTranscribing = false;
      _restartRecording();
      return;
    }

    if (path == null || path.isEmpty) {
      debugPrint('🎙️ [VoiceService] No audio path returned');
      _isTranscribing = false;
      _restartRecording();
      return;
    }

    String transcript = '';
    try {
      final file = File(path);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        transcript = await _callWhisper(bytes);
        try {
          await file.delete();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('🎙️ [VoiceService] ❌ Transcription error: $e');
    }

    _isTranscribing = false;

    if (!_isListening)
      return; // stopListening() was called during transcription

    if (_isMeaningfulTranscript(transcript)) {
      debugPrint('🎙️ [VoiceService] Transcript: "$transcript"');
      final financeCmd = _checkFinanceCommand(transcript);
      if (financeCmd != null) {
        debugPrint(
          '🎙️ [VoiceService] Finance panel command → ${financeCmd ? "open" : "close"} (consumed)',
        );
        _financePanelCtrl.add(financeCmd);
        // Finance commands are handled internally — ArchWidget is not notified,
        // so VoiceService owns the restart.
        _restartRecording();
      } else {
        _onResult?.call(transcript, true);
        // ArchWidget's onResult triggers _handleUtterance → stopListening()
        // → onComplete → _startListening(). Starting the recorder here would
        // race with that stopListening() call and cause a rapid WASAPI
        // start/stop cycle that crashes the native audio layer on Windows.
      }
    } else {
      // No meaningful transcript (silence, noise) — keep the session alive.
      _restartRecording();
    }
  }

  Future<void> _restartRecording() async {
    if (!_isListening || _isRestarting) return;
    _isRestarting = true;
    _hasSpeech = false;
    _speechStart = null;
    _silenceTimer?.cancel();
    _silenceTimer = null;

    // Amplitude subscription is kept alive for the service lifetime.
    try {
      final ok = await _startRecording();
      if (ok) {
        debugPrint(
          '🎙️ [VoiceService] Recording restarted for continuous listen',
        );
      } else {
        _isListening = false;
        final cb = _onComplete;
        _onComplete = null;
        cb?.call();
      }
    } catch (e) {
      debugPrint('🎙️ [VoiceService] ❌ Restart failed: $e');
      _isListening = false;
      final cb = _onComplete;
      _onComplete = null;
      cb?.call();
    } finally {
      _isRestarting = false;
    }
  }

  Future<String> _callWhisper(List<int> bytes) async {
    debugPrint(
      '🎙️ [VoiceService] Sending ${bytes.length} bytes to Whisper endpoint',
    );
    final formData = FormData.fromMap({
      'audio': MultipartFile.fromBytes(bytes, filename: 'utterance.wav'),
    });
    try {
      final response = await ApiService.instance.post<Map<String, dynamic>>(
        '/transcribe/audio',
        data: formData,
      );
      return (response.data?['text'] as String?) ?? '';
    } on DioException catch (e) {
      final body = e.response?.data;
      debugPrint(
        '🎙️ [VoiceService] ❌ Whisper HTTP ${e.response?.statusCode}: $body',
      );
      rethrow;
    }
  }

  Future<void> stopListening() async {
    if (!_isListening) return;
    debugPrint('🎙️ [VoiceService] stopListening()');
    _isListening = false;
    _listenForTimer?.cancel();
    _listenForTimer = null;
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _maxRecordingTimer?.cancel();
    _maxRecordingTimer = null;
    _maxSpeechTimer?.cancel();
    _maxSpeechTimer = null;
    _hasSpeech = false;

    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (e) {
      debugPrint('🎙️ [VoiceService] Error stopping recorder: $e');
    }

    final cb = _onComplete;
    _onComplete = null;
    cb?.call();
  }

  bool get isListening => _isListening;

  /// Returns true when the transcript contains at least one real content word.
  ///
  /// Guards against Whisper transcribing mumbles/noise as filler tokens.
  /// Single-word commands ("pause", "stop", "next" etc.) are explicitly
  /// whitelisted so they are never discarded by the filler filter.
  static bool _isMeaningfulTranscript(String t) {
    final stripped = t.trim().toLowerCase();
    if (stripped.isEmpty) return false;

    // Known single-word commands that are always valid despite being short.
    const validShort = {
      'pause',
      'stop',
      'next',
      'previous',
      'mute',
      'unmute',
      'resume',
      'play',
      'skip',
      'louder',
      'quieter',
    };
    final bare = stripped.replaceAll(RegExp(r'[.,!?]'), '');
    if (validShort.contains(bare)) return true;

    // Strip filler words; one real content word is a legitimate command.
    const fillers = {
      'um',
      'uh',
      'hmm',
      'mm',
      'ah',
      'oh',
      'er',
      'the',
      'a',
      'and',
    };
    final words = stripped
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1 && !fillers.contains(w))
        .toList();
    return words.isNotEmpty;
  }

  static String _stripMarkdown(String text) {
    return text
        .replaceAllMapped(
          RegExp(r'\*\*(.+?)\*\*', dotAll: true),
          (m) => m.group(1)!,
        )
        .replaceAllMapped(
          RegExp(r'\*(.+?)\*', dotAll: true),
          (m) => m.group(1)!,
        )
        .replaceAll(RegExp(r'#+\s*'), '')
        .replaceAllMapped(RegExp(r'`+([^`]*)`+'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '')
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'^---+$', multiLine: true), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }
}
