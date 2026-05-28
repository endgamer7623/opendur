import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Typography system for OpenDur.
///
/// Display  → DM Serif Display (headlines, amounts header)
/// Body     → DM Sans (all body copy, labels, buttons)
/// Mono     → JetBrains Mono (all currency / numeric values)
abstract final class AppTextStyles {
  // ── Display (DM Serif Display) ─────────────────────────────────────────────
  static TextStyle get displayLarge => GoogleFonts.dmSerifDisplay(
        fontSize: 40.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextPrimary,
        height: 1.1,
      );

  static TextStyle get displayMedium => GoogleFonts.dmSerifDisplay(
        fontSize: 32.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextPrimary,
        height: 1.15,
      );

  static TextStyle get displaySmall => GoogleFonts.dmSerifDisplay(
        fontSize: 24.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextPrimary,
        height: 1.2,
      );

  // ── Headlines (DM Sans) ───────────────────────────────────────────────────
  static TextStyle get headlineLarge => GoogleFonts.dmSans(
        fontSize: 22.sp,
        fontWeight: FontWeight.w700,
        color: AppColors.lightTextPrimary,
        height: 1.25,
      );

  static TextStyle get headlineMedium => GoogleFonts.dmSans(
        fontSize: 18.sp,
        fontWeight: FontWeight.w600,
        color: AppColors.lightTextPrimary,
        height: 1.3,
      );

  static TextStyle get headlineSmall => GoogleFonts.dmSans(
        fontSize: 16.sp,
        fontWeight: FontWeight.w600,
        color: AppColors.lightTextPrimary,
        height: 1.35,
      );

  // ── Body (DM Sans) ────────────────────────────────────────────────────────
  static TextStyle get bodyLarge => GoogleFonts.dmSans(
        fontSize: 16.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextPrimary,
        height: 1.5,
      );

  static TextStyle get bodyMedium => GoogleFonts.dmSans(
        fontSize: 14.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextPrimary,
        height: 1.5,
      );

  static TextStyle get bodySmall => GoogleFonts.dmSans(
        fontSize: 12.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextSecondary,
        height: 1.5,
      );

  // ── Label (DM Sans) ───────────────────────────────────────────────────────
  static TextStyle get labelLarge => GoogleFonts.dmSans(
        fontSize: 14.sp,
        fontWeight: FontWeight.w600,
        color: AppColors.lightTextPrimary,
        letterSpacing: 0.1,
      );

  static TextStyle get labelMedium => GoogleFonts.dmSans(
        fontSize: 12.sp,
        fontWeight: FontWeight.w500,
        color: AppColors.lightTextSecondary,
        letterSpacing: 0.2,
      );

  static TextStyle get labelSmall => GoogleFonts.dmSans(
        fontSize: 11.sp,
        fontWeight: FontWeight.w500,
        color: AppColors.lightTextMuted,
        letterSpacing: 0.3,
      );

  static TextStyle get labelXSmall => GoogleFonts.dmSans(
        fontSize: 9.sp,
        fontWeight: FontWeight.w500,
        color: AppColors.lightTextMuted,
        letterSpacing: 0.4,
      );

  // ── Monospace / currency (JetBrains Mono) ─────────────────────────────────
  static TextStyle get amountLarge => GoogleFonts.jetBrainsMono(
        fontSize: 32.sp,
        fontWeight: FontWeight.w700,
        color: AppColors.lightTextPrimary,
        letterSpacing: -0.5,
      );

  static TextStyle get amountMedium => GoogleFonts.jetBrainsMono(
        fontSize: 22.sp,
        fontWeight: FontWeight.w600,
        color: AppColors.lightTextPrimary,
        letterSpacing: -0.3,
      );

  static TextStyle get amountSmall => GoogleFonts.jetBrainsMono(
        fontSize: 16.sp,
        fontWeight: FontWeight.w500,
        color: AppColors.lightTextPrimary,
      );

  static TextStyle get amountTiny => GoogleFonts.jetBrainsMono(
        fontSize: 13.sp,
        fontWeight: FontWeight.w400,
        color: AppColors.lightTextSecondary,
      );

  // ── Helpers ───────────────────────────────────────────────────────────────
  static TextStyle amountColored(Color color, {double fontSize = 22}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: fontSize.sp,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: -0.3,
      );
}
