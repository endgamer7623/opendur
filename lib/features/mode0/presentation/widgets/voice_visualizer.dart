import 'dart:math';

import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';

/// Five animated bars that react to microphone input.
///
/// When [isListening] is true and [soundLevel] is near zero the bars do a
/// gentle phase-offset sine-wave idle. When [soundLevel] rises the bars grow
/// proportionally — centre bar tallest, outer bars shorter.
class VoiceVisualizer extends StatefulWidget {
  final bool isListening;
  final double soundLevel; // 0.0 (silence) → 1.0 (max)

  const VoiceVisualizer({
    required this.isListening,
    this.soundLevel = 0.0,
    super.key,
  });

  @override
  State<VoiceVisualizer> createState() => _VoiceVisualizerState();
}

class _VoiceVisualizerState extends State<VoiceVisualizer>
    with SingleTickerProviderStateMixin {
  static const _barCount = 5;
  static const _minH = 3.0;
  static const _maxH = 22.0;
  // Centre bar tallest — natural waveform silhouette
  static const _shape = [0.55, 0.80, 1.0, 0.80, 0.55];

  // Single controller drives the idle sine wave (0 → 1 forward repeat).
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    debugPrint('🎙️ [VoiceVisualizer] init listening=${widget.isListening}');
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    if (widget.isListening) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(VoiceVisualizer old) {
    super.didUpdateWidget(old);
    if (widget.isListening && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.isListening && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double _barHeight(int i) {
    if (!widget.isListening) return _minH;

    // Phase-offset sine — each bar oscillates independently
    final phase = (i / _barCount) * 2 * pi;
    final wave = (sin(_ctrl.value * 2 * pi + phase) + 1) / 2; // 0..1

    // Idle: subtle pulse at ~25 % of max range
    final idleH = _minH + (_maxH - _minH) * wave * 0.25 * _shape[i];

    // Reactive: grows with soundLevel, shaped by _shape[i]
    final reactiveH = _minH + (_maxH - _minH) * widget.soundLevel * _shape[i];

    // Quick blend: above ~5 % level we mostly show reactive height
    final blend = (widget.soundLevel * 4).clamp(0.0, 1.0);
    return idleH * (1 - blend) + reactiveH * blend;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) => SizedBox(
        width: 32,
        height: _maxH,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(_barCount, (i) {
            return Container(
              width: 3,
              height: _barHeight(i),
              decoration: BoxDecoration(
                color: widget.isListening
                    ? AppColors.durGold
                    : AppColors.durTextMuted,
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        ),
      ),
    );
  }
}
