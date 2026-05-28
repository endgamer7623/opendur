import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/theme/app_theme.dart';
import 'package:opendur/features/wallpaper/wallpaper_router.dart';

/// Full-screen finance app panel that slides up over the sidebar.
///
/// Uses the existing [wallpaperRouterProvider] GoRouter (separate navigator
/// key) so all Mode 1 finance screens work unchanged.
/// A MediaQuery override sets the logical size to 390×844 so that
/// ScreenUtilInit(360, 800) computes the same scale as classic Mode 1,
/// matching the wallpaper _Mode1Panel approach.
class FinancePanelOverlay extends ConsumerWidget {
  final VoidCallback onClose;
  const FinancePanelOverlay({required this.onClose, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(wallpaperRouterProvider);

    return MediaQuery(
      data: const MediaQueryData(size: Size(390, 844)),
      child: ScreenUtilInit(
        designSize: const Size(360, 800),
        minTextAdapt: true,
        builder: (ctx, _) => MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          routerConfig: router,
          // builder wraps every route — the close button floats above all screens.
          builder: (context, child) => Stack(
            children: [
              child ?? const SizedBox.shrink(),
              Positioned(
                top: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: GestureDetector(
                      onTap: onClose,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.durDark.withAlpha(180),
                        ),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.durTextSecondary,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
