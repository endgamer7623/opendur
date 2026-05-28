import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/features/mode0/presentation/widgets/voice_visualizer.dart';

// 1.5 inches × 0.7 cm in logical pixels at Windows 96 DPI baseline.
// At any scaling level Flutter's logical pixels map to the same physical size.
const _kArchW = 144.0; // 1.5 in × 96 DPI
const _kArchH = 27.0;  // 0.7 cm × 37.8 px/cm

/// Compact pill at the top of the sidebar.
///
/// Continuously listens for voice. Finance commands are handled by
/// [VoiceService] internally (emitted on [financePanelStream]).
/// All other transcripts are forwarded to [onCommand] for DUR AI processing.
class ArchWidget extends StatefulWidget {
  final Future<void> Function(String text) onCommand;
  const ArchWidget({required this.onCommand, super.key});

  @override
  State<ArchWidget> createState() => _ArchWidgetState();
}

class _ArchWidgetState extends State<ArchWidget> {
  bool _isListening = false;
  bool _isProcessing = false;
  double _soundLevel = 0.0;
  String _transcript = '';
  Timer? _watchdog;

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
    if (_isListening) VoiceService.instance.stopListening();
    super.dispose();
  }

  Future<void> _startListening() async {
    if (_isListening || _isProcessing || !mounted) return;
    setState(() {
      _isListening = true;
      _transcript = '';
      _soundLevel = 0.0;
    });

    final ok = await VoiceService.instance.listen(
      onResult: (text, isFinal) {
        if (!mounted) return;
        setState(() => _transcript = text);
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

  @override
  Widget build(BuildContext context) {
    final label = _isProcessing
        ? 'Thinking…'
        : _isListening && _transcript.isNotEmpty
            ? _transcript
            : _isListening
                ? 'Listening…'
                : 'DUR';

    return GestureDetector(
      onTap: _isListening ? null : _startListening,
      child: Container(
        width: _kArchW,
        height: _kArchH,
        decoration: BoxDecoration(
          color: AppColors.durSurface.withAlpha(180),
          borderRadius: BorderRadius.circular(_kArchH / 2),
          border: Border.all(color: AppColors.durBorder),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Status dot
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isProcessing
                    ? AppColors.warning
                    : _isListening
                        ? AppColors.positive
                        : AppColors.durTextMuted,
              ),
            ),
            const SizedBox(width: 5),

            // Label / transcript
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _isListening || _isProcessing
                      ? AppColors.durTextPrimary
                      : AppColors.durGold,
                  fontSize: _kArchH * 0.44,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ),

            // Waveform (only while listening)
            if (_isListening) ...[
              const SizedBox(width: 4),
              SizedBox(
                width: 20,
                height: _kArchH * 0.55,
                child: VoiceVisualizer(
                  isListening: _isListening,
                  soundLevel: _soundLevel,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
