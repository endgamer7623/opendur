import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';

/// Dur's avatar — a geometric diamond icon in durGold.
class DurAvatar extends StatelessWidget {
  final double size;

  const DurAvatar({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.cardGradientStart.withValues(alpha: 0.15),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.cardGradientStart.withValues(alpha: 0.4)),
      ),
      child: Center(
        child: Icon(Icons.diamond, color: AppColors.cardGradientStart, size: size * 0.5),
      ),
    );
  }
}
