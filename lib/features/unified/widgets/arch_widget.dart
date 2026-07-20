import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/features/mode0/presentation/widgets/voice_visualizer.dart';
import 'package:opendur/features/unified/domain/spotify_now_playing_model.dart';
import 'package:opendur/features/unified/presentation/spotify_providers.dart';

// Height: 0.7 cm in logical pixels at Windows 96 DPI baseline — at any
// scaling level Flutter's logical pixels map to the same physical size.
// Width: wider than the original 1.5in (144px) to leave room for the mini
// clock in the idle inline-controls layout without cramping the track
// title/controls. Still well within the idle host window's 280px width
// (which centers this pill) and the full sidebar's ~252px interior width.
const _kArchW = 200.0;
const _kArchH = 27.0;  // 0.7 cm × 37.8 px/cm
const _kArchExpandedH = 60.0;

/// Compact "Dynamic Island"-style pill at the top of the sidebar.
///
/// Continuously listens for voice in the background — [VoiceService] only
/// ever stops on a finalized utterance, so "actively listening with no
/// transcript yet" is the normal resting state, not a rare event. Because of
/// that, this pill's default idle face shows the Spotify now-playing track
/// (tap to expand into prev/pause/next) rather than a permanent "Listening…"
/// label; voice only takes over the face once there's a live transcript or
/// a command is being processed. Finance commands are handled by
/// [VoiceService] internally (emitted on [financePanelStream]); all other
/// transcripts are forwarded to [onCommand] for DUR AI processing.
class ArchWidget extends ConsumerStatefulWidget {
  final Future<void> Function(String text) onCommand;

  /// Whether tapping the Spotify face expands it into prev/pause/next
  /// controls. Off in the 35px-tall idle "Dynamic Island" window, where
  /// there's no vertical room for the expanded row — the compact face
  /// already has a working play/pause button on its own.
  final bool showExpanded;

  /// Called when the track/art area is tapped while [showExpanded] is
  /// false, instead of expanding. Lets the host (the idle island) wake up
  /// explicitly on an intentional tap, without every transport-button press
  /// implicitly doing the same — the host must NOT wake on those.
  final VoidCallback? onWake;

  /// Called on every mini-player button press (play/pause, prev, next, mic
  /// toggle) — distinct from [onWake]. Clicking any button here still gives
  /// this app's native window OS focus, which can trip the host's own
  /// "foreign window changed" wake logic; this lets the host briefly
  /// suppress that without the click being treated as an explicit wake.
  final VoidCallback? onInteract;

  const ArchWidget({
    required this.onCommand,
    this.showExpanded = true,
    this.onWake,
    this.onInteract,
    super.key,
  });

  @override
  ConsumerState<ArchWidget> createState() => _ArchWidgetState();
}

class _ArchWidgetState extends ConsumerState<ArchWidget> {
  bool _isListening = false;
  bool _isProcessing = false;
  double _soundLevel = 0.0;
  String _transcript = '';
  Timer? _watchdog;

  bool _expanded = false;
  Timer? _collapseTimer;

  // Persisted (Hive) — survives app restart/close-and-reopen.
  late bool _listeningEnabled = VoiceService.listeningEnabled;

  @override
  void initState() {
    super.initState();
    _watchdog = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || _isListening || _isProcessing) return;
      _startListening();
    });
    _startListening();
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _collapseTimer?.cancel();
    if (_isListening) VoiceService.instance.stopListening();
    super.dispose();
  }

  Future<void> _startListening() async {
    if (_isListening || _isProcessing || !mounted || !_listeningEnabled) return;
    setState(() {
      _isListening = true;
      _transcript = '';
      _soundLevel = 0.0;
    });

    final ok = await VoiceService.instance.listen(
      onResult: (text, isFinal) {
        if (!mounted) return;
        setState(() {
          _transcript = text;
          if (text.trim().isNotEmpty) _collapse();
        });
        if (isFinal && text.trim().isNotEmpty) _handleUtterance(text);
      },
      onSoundLevel: (lvl) {
        if (!mounted) return;
        setState(() => _soundLevel = lvl);
      },
      onComplete: () {
        if (!mounted) return;
        setState(() {
          _isListening = false;
          _soundLevel = 0.0;
        });
        if (!_isProcessing) {
          Future.delayed(const Duration(milliseconds: 600), _startListening);
        }
      },
    );

    if (!ok && mounted) setState(() => _isListening = false);
  }

  Future<void> _handleUtterance(String text) async {
    if (_isProcessing) return;
    setState(() {
      _isProcessing = true;
      _isListening = false;
      _transcript = text;
      _soundLevel = 0.0;
    });
    await VoiceService.instance.stopListening();
    try {
      await widget.onCommand(text);
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _transcript = '';
        });
        _startListening();
      }
    }
  }

  // ── Listening on/off — persists across app restarts via Hive ─────────────

  Future<void> _toggleListeningEnabled() async {
    widget.onInteract?.call();
    final next = !_listeningEnabled;
    setState(() => _listeningEnabled = next);
    await VoiceService.instance.setListeningEnabled(next);
    if (mounted) setState(() => _isListening = VoiceService.instance.isListening);
    if (next) _startListening();
  }

  // ── Expand / collapse (Spotify controls) ────────────────────────────────

  void _toggleExpanded() {
    if (!widget.showExpanded) {
      widget.onWake?.call();
      return;
    }
    setState(() => _expanded = !_expanded);
    if (_expanded) _armAutoCollapse();
  }

  void _armAutoCollapse() {
    _collapseTimer?.cancel();
    _collapseTimer = Timer(const Duration(seconds: 6), _collapse);
  }

  void _collapse() {
    _collapseTimer?.cancel();
    if (_expanded && mounted) setState(() => _expanded = false);
  }

  // ── Spotify actions ──────────────────────────────────────────────────────

  Future<void> _togglePlayback(bool isPlaying) async {
    widget.onInteract?.call();
    final repo = ref.read(spotifyRepositoryProvider);
    try {
      isPlaying ? await repo.pause() : await repo.resume();
    } catch (_) {}
    ref.invalidate(spotifyNowPlayingProvider);
  }

  Future<void> _skip(bool forward) async {
    widget.onInteract?.call();
    final repo = ref.read(spotifyRepositoryProvider);
    try {
      forward ? await repo.next() : await repo.previous();
    } catch (_) {}
    _armAutoCollapse();
    // Give Spotify a beat to update its playback state before re-polling.
    await Future.delayed(const Duration(milliseconds: 250));
    ref.invalidate(spotifyNowPlayingProvider);
  }

  Future<void> _connectSpotify() async {
    try {
      await ref.read(spotifyRepositoryProvider).connect();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    // Voice takes over the face the moment there's something to show —
    // a live transcript, or the assistant actively processing a command.
    final voiceActive = _isProcessing || _transcript.isNotEmpty;
    if (voiceActive && _expanded) {
      // Don't fight for space with the live transcript.
      WidgetsBinding.instance.addPostFrameCallback((_) => _collapse());
    }

    final spotify = ref.watch(spotifyNowPlayingProvider).valueOrNull;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: _kArchW,
      height: (_expanded && !voiceActive) ? _kArchExpandedH : _kArchH,
      decoration: BoxDecoration(
        color: AppColors.durSurface.withAlpha(180),
        borderRadius: BorderRadius.circular(voiceActive || !_expanded ? _kArchH / 2 : 16),
        border: Border.all(color: AppColors.durBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: voiceActive
          ? _VoiceFace(
              processing: _isProcessing,
              listening: _isListening,
              transcript: _transcript,
              soundLevel: _soundLevel,
              listeningEnabled: _listeningEnabled,
              onToggleListening: _toggleListeningEnabled,
            )
          : (spotify?.playing != null)
              ? _SpotifyFace(
                  now: spotify!.playing!,
                  expanded: _expanded,
                  // No expand row to reveal prev/next (idle "Dynamic Island"
                  // has no vertical room for it) — show them inline instead.
                  showInlineControls: !widget.showExpanded,
                  onTapArt: _toggleExpanded,
                  onTogglePlay: () => _togglePlayback(spotify.playing!.isPlaying),
                  onNext: () => _skip(true),
                  onPrevious: () => _skip(false),
                  listeningEnabled: _listeningEnabled,
                  onToggleListening: _toggleListeningEnabled,
                )
              : _IdleFace(
                  connected: spotify?.authorized ?? false,
                  onTap: _isListening ? null : _startListening,
                  onConnect: _connectSpotify,
                  listeningEnabled: _listeningEnabled,
                  onToggleListening: _toggleListeningEnabled,
                ),
    );
  }
}

// ── Mic on/off toggle — the "stop listening" button, shared by all faces ────
// Persists via VoiceService.listeningEnabled (Hive), so it survives the app
// being closed and reopened, not just this widget's lifetime.

class _MicToggle extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _MicToggle({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Icon(
          enabled ? Icons.mic_rounded : Icons.mic_off_rounded,
          size: 12,
          color: enabled ? AppColors.durTextMuted : AppColors.negative,
        ),
      ),
    );
  }
}

// ── Voice face (transcript / thinking) — unchanged from the original pill ───

class _VoiceFace extends StatelessWidget {
  final bool processing;
  final bool listening;
  final String transcript;
  final double soundLevel;
  final bool listeningEnabled;
  final VoidCallback onToggleListening;

  const _VoiceFace({
    required this.processing,
    required this.listening,
    required this.transcript,
    required this.soundLevel,
    required this.listeningEnabled,
    required this.onToggleListening,
  });

  @override
  Widget build(BuildContext context) {
    final label = processing ? 'Thinking…' : transcript;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _MicToggle(enabled: listeningEnabled, onTap: onToggleListening),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.durTextPrimary,
                fontSize: _kArchH * 0.44,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (listening && !processing) ...[
            const SizedBox(width: 4),
            SizedBox(
              width: 20,
              height: _kArchH * 0.55,
              child: VoiceVisualizer(isListening: listening, soundLevel: soundLevel),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Idle face — no track playing, original "DUR" resting state ──────────────

class _IdleFace extends StatelessWidget {
  final bool connected;
  final VoidCallback? onTap;
  final VoidCallback onConnect;
  final bool listeningEnabled;
  final VoidCallback onToggleListening;

  const _IdleFace({
    required this.connected,
    required this.onTap,
    required this.onConnect,
    required this.listeningEnabled,
    required this.onToggleListening,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _MicToggle(enabled: listeningEnabled, onTap: onToggleListening),
            const SizedBox(width: 3),
            const Expanded(
              child: Text(
                'DUR',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.durGold,
                  fontSize: _kArchH * 0.44,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            if (!connected)
              GestureDetector(
                onTap: onConnect,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.music_note_rounded, size: 14, color: AppColors.durTextMuted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Spotify face — compact now-playing, expandable into full controls ───────

class _SpotifyFace extends StatelessWidget {
  final SpotifyNowPlaying now;
  final bool expanded;

  /// Show small prev/next buttons directly in the compact row. Used where
  /// there's no expand row to reveal them (the idle "Dynamic Island" has no
  /// vertical room for it) — everywhere else, expand-to-reveal is enough.
  final bool showInlineControls;

  final VoidCallback onTapArt;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final bool listeningEnabled;
  final VoidCallback onToggleListening;

  const _SpotifyFace({
    required this.now,
    required this.expanded,
    required this.showInlineControls,
    required this.onTapArt,
    required this.onTogglePlay,
    required this.onNext,
    required this.onPrevious,
    required this.listeningEnabled,
    required this.onToggleListening,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          // No fixed height here — this row sizes itself to its tallest
          // child (~18px). Wrapping it in an exact SizedBox previously
          // caused an overflow whenever the host window's actual available
          // space came in smaller than expected (e.g. pill mode, where DPI
          // scaling between this app's custom native window and
          // window_manager's setSize() doesn't line up 1:1).
          child: Row(
            children: [
              _MicToggle(enabled: listeningEnabled, onTap: onToggleListening),
              if (showInlineControls) ...[
                const SizedBox(width: 2),
                _ControlButton(icon: Icons.skip_previous_rounded, onTap: onPrevious, size: 14),
                const SizedBox(width: 2),
              ],
              if (!showInlineControls)
                GestureDetector(
                  onTap: onTapArt,
                  behavior: HitTestBehavior.opaque,
                  child: _AlbumArt(url: now.albumArtUrl, size: 18),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  onTap: onTapArt,
                  behavior: HitTestBehavior.opaque,
                  child: Text(
                    // Inline-controls layout is tight on width — drop the
                    // artist name so the track title stays readable.
                    showInlineControls || now.artist.isEmpty
                        ? now.track
                        : '${now.track} · ${now.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.durTextPrimary,
                      fontSize: _kArchH * 0.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onTogglePlay,
                behavior: HitTestBehavior.opaque,
                child: Icon(
                  now.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 16,
                  color: AppColors.durGold,
                ),
              ),
              if (showInlineControls) ...[
                const SizedBox(width: 2),
                _ControlButton(icon: Icons.skip_next_rounded, onTap: onNext, size: 14),
                const SizedBox(width: 4),
                const _MiniClock(),
              ],
            ],
          ),
        ),
        if (expanded) ...[
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ControlButton(icon: Icons.skip_previous_rounded, onTap: onPrevious, size: 20),
                const SizedBox(width: 14),
                _ControlButton(
                  icon: now.isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                  onTap: onTogglePlay,
                  size: 28,
                  color: AppColors.durGold,
                ),
                const SizedBox(width: 14),
                _ControlButton(icon: Icons.skip_next_rounded, onTap: onNext, size: 20),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: now.progress,
                minHeight: 2,
                backgroundColor: AppColors.durBorder,
                color: AppColors.durGold,
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

// ── Mini clock — shown next to the Spotify mini player in the idle
// "Dynamic Island" only (showInlineControls), where there's no room for the
// full TimeDateWidget shown at the bottom of the full sidebar. ──────────────

class _MiniClock extends StatefulWidget {
  const _MiniClock();

  @override
  State<_MiniClock> createState() => _MiniClockState();
}

class _MiniClockState extends State<_MiniClock> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    // Minute resolution is all this pill has room for — reschedule aligned
    // to the next minute boundary instead of ticking every second.
    _scheduleNextTick();
  }

  void _scheduleNextTick() {
    final delay = Duration(seconds: 60 - _now.second);
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleNextTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _time {
    final raw = _now.hour;
    final h = raw % 12 == 0 ? 12 : raw % 12;
    final m = _now.minute.toString().padLeft(2, '0');
    final period = raw < 12 ? 'AM' : 'PM';
    return '$h:$m $period';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _time,
      style: const TextStyle(
        color: AppColors.durTextMuted,
        fontSize: _kArchH * 0.32,
        fontWeight: FontWeight.w500,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final Color? color;

  const _ControlButton({required this.icon, required this.onTap, required this.size, this.color});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Icon(icon, size: size, color: color ?? AppColors.durTextPrimary),
    );
  }
}

class _AlbumArt extends StatelessWidget {
  final String? url;
  final double size;

  const _AlbumArt({required this.url, required this.size});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(4);
    if (url == null || url!.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: AppColors.durBorder, borderRadius: radius),
        child: Icon(Icons.music_note_rounded, size: size * 0.65, color: AppColors.durTextMuted),
      );
    }
    return ClipRRect(
      borderRadius: radius,
      child: CachedNetworkImage(
        imageUrl: url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => Container(color: AppColors.durBorder),
        errorWidget: (_, _, _) => Icon(Icons.music_note_rounded, size: size * 0.65, color: AppColors.durTextMuted),
      ),
    );
  }
}
