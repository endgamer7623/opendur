import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:opendur/core/constants/app_colors.dart';

/// Base shimmer wrapper. Wrap any placeholder widget inside this.
class LoadingShimmer extends StatelessWidget {
  final Widget child;

  const LoadingShimmer({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.lightBorder,
      highlightColor: AppColors.lightSurface,
      child: child,
    );
  }
}


/// Shimmer for a list tile.
class ListTileShimmer extends StatelessWidget {
  const ListTileShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return LoadingShimmer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.lightBorder,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 14,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.lightBorder,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 12,
                    width: 120,
                    decoration: BoxDecoration(
                      color: AppColors.lightBorder,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 80,
              height: 20,
              decoration: BoxDecoration(
                color: AppColors.lightBorder,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Generates N shimmer list tiles.
class ShimmerList extends StatelessWidget {
  final int count;
  const ShimmerList({super.key, this.count = 5});

  // Height of one ListTileShimmer: 44px row + 10px × 2 vertical padding.
  static const _tileHeight = 64.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // When placed in a bounded box (e.g. an Expanded section), only render
        // as many tiles as fit so the Column never overflows. In an unbounded
        // box (e.g. a SliverToBoxAdapter) render the full [count].
        var tiles = count;
        if (constraints.hasBoundedHeight) {
          tiles = (constraints.maxHeight ~/ _tileHeight).clamp(0, count);
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(tiles, (_) => const ListTileShimmer()),
        );
      },
    );
  }
}
