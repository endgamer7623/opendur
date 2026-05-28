import 'package:flutter/material.dart';

/// All brand colours for OpenDur.
/// Dark theme is primary; every colour here is chosen for dark backgrounds.
abstract final class AppColors {
  // ── Brand ──────────────────────────────────────────────────────────────────
  static const Color durGold = Color(0xFFD4A843);
  static const Color durDark = Color(0xFF0D0F14);
  static const Color durSurface = Color(0xFF161A23);
  static const Color durBorder = Color(0xFF252A36);
  static const Color durTextPrimary = Color(0xFFF1F3F8);
  static const Color durTextSecondary = Color(0xFF8B95A8);
  static const Color durTextMuted = Color(0xFF4A5568);

  // ── Three-Box colours ──────────────────────────────────────────────────────
  /// Box 1 — Bills Vault
  static const Color billsColor = Color(0xFFE05252);
  static const Color billsColorLight = Color(0xFFFF7676);
  static const Color billsColorDim = Color(0x33E05252);

  /// Box 2 — Savings Core
  static const Color savingsColor = Color(0xFF3B82F6);
  static const Color savingsColorLight = Color(0xFF60A5FA);
  static const Color savingsColorDim = Color(0x333B82F6);

  /// Box 3 — Investment Wallet
  static const Color investmentsColor = Color(0xFFD4A843);
  static const Color investmentsColorLight = Color(0xFFE8C86D);
  static const Color investmentsColorDim = Color(0x33D4A843);

  // ── Status ─────────────────────────────────────────────────────────────────
  static const Color positive = Color(0xFF22C55E);
  static const Color negative = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF38BDF8);

  // ── Asset-category palette (for pie chart) ─────────────────────────────────
  static const Color catGovernment = Color(0xFF14B8A6); // teal
  static const Color catEquity = Color(0xFFD4A843); // gold
  static const Color catFund = Color(0xFF3B82F6); // blue
  static const Color catProperty = Color(0xFFE05252); // coral
  static const Color catAlternative = Color(0xFF22C55E); // green
  static const Color catBanking = Color(0xFF8B5CF6); // violet

  // ── Light theme palette ────────────────────────────────────────────────────
  static const Color lightBg            = Color(0xFFF5F7FA);
  static const Color lightSurface       = Color(0xFFFFFFFF);
  static const Color lightBorder        = Color(0xFFE8EDF5);
  static const Color lightTextPrimary   = Color(0xFF1A1D23);
  static const Color lightTextSecondary = Color(0xFF6B7280);
  static const Color lightTextMuted     = Color(0xFFB0B8C4);

  // ── Hero card gradient (blue) ──────────────────────────────────────────────
  static const Color cardGradientStart = Color(0xFF2B4AE8);
  static const Color cardGradientEnd   = Color(0xFF4F6FE8);
  static const Color cardGradientMid   = Color(0xFF7C3AED);

  // ── Misc ───────────────────────────────────────────────────────────────────
  static const Color transparent = Colors.transparent;
  static const Color white = Colors.white;
  static const Color black = Colors.black;

  /// Returns the accent colour for a given box index (1-based).
  static Color boxColor(int box) {
    switch (box) {
      case 1:
        return billsColor;
      case 2:
        return savingsColor;
      case 3:
        return investmentsColor;
      default:
        return durGold;
    }
  }
}
