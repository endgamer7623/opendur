import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';

/// Animated three-dot typing indicator.
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with TickerProviderStateMixin {
  late final List<AnimationController> _controllers;
  late final List<Animation<double>> _animations;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(
      3,
      (i) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      )..repeat(reverse: true),
    );

    _animations = _controllers.asMap().entries.map((e) {
      return Tween<double>(begin: 0, end: 6).animate(
        CurvedAnimation(
          parent: e.value,
          curve: Interval(e.key * 0.2, (e.key * 0.2) + 0.6,
              curve: Curves.easeInOut),
        ),
      );
    }).toList();

    // Stagger start
    for (int i = 0; i < _controllers.length; i++) {
      Future.delayed(Duration(milliseconds: i * 150), () {
        if (mounted) _controllers[i].forward();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        return AnimatedBuilder(
          animation: _animations[i],
          builder: (_, _) => Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: AppColors.cardGradientStart
                  .withValues(alpha: 0.5 + (_animations[i].value / 12)),
              shape: BoxShape.circle,
            ),
            transform: Matrix4.translationValues(
                0, -_animations[i].value, 0),
          ),
        );
      }),
    );
  }
}
