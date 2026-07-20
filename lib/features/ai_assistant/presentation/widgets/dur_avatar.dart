import 'package:flutter/material.dart';
import '../dur_theme.dart';

/// Dur's avatar — a geometric diamond icon in the Dur accent colour.
class DurAvatar extends StatelessWidget {
  final double size;

  const DurAvatar({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: durAccent.withValues(alpha: 0.15),
        shape: BoxShape.circle,
        border: Border.all(color: durAccent.withValues(alpha: 0.4)),
      ),
      child: Center(
        child: Icon(Icons.diamond, color: durAccent, size: size * 0.5),
      ),
    );
  }
}
