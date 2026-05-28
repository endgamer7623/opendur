import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';

/// Standard AppBar for OpenDur screens.
class OpenDurAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool showSettings;
  final bool automaticallyImplyLeading;
  final Widget? leading;
  final Color? backgroundColor;

  const OpenDurAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showSettings = false,
    this.automaticallyImplyLeading = true,
    this.leading,
    this.backgroundColor,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: backgroundColor ?? AppColors.lightSurface,
      title: Text(title, style: AppTextStyles.headlineMedium),
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leading,
      iconTheme: const IconThemeData(color: AppColors.lightTextPrimary),
      actions: [
        ...?actions,
        if (showSettings)
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => context.push(AppRoutes.settings),
          ),
      ],
    );
  }
}
