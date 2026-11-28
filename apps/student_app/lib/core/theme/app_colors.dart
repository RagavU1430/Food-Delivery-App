import 'package:flutter/material.dart';

/// Design tokens unified between PRD Section 7.1 and Stitch "PG Food Mobile UI".
class AppColors {
  const AppColors._();

  // Brand & Surfaces
  static const Color primary = Color(0xFFE1A729);
  static const Color primaryDark = Color(0xFF7C5800);
  static const Color primaryTint = Color(0xFFFCF6E8);
  static const Color primaryFixed = Color(0xFFFFDEA7);

  static const Color background = Color(0xFFFCF9F8);
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF6F3F2);
  static const Color surfaceContainer = Color(0xFFF0EDED);
  static const Color surfaceContainerHigh = Color(0xFFEAE7E7);

  // Typography & Borders
  static const Color textPrimary = Color(0xFF222222);
  static const Color textSecondary = Color(0xFF6B6B6B);
  static const Color border = Color(0xFFE5E5E0);

  // Semantic & Dietary
  static const Color success = Color(0xFF006E2F);
  static const Color successLight = Color(0xFF2BCA62);
  static const Color error = Color(0xFFBA1A1A);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color warning = Color(0xFFED6C02);

  // Nutritional Macros (Stitch DESIGN.md)
  static const Color macroProtein = Color(0xFF3B82F6);
  static const Color macroCarbs = Color(0xFFF97316);
  static const Color macroFat = Color(0xFF10B981);

  static const Color disabledBg = Color(0xFFEAEAE6);
  static const Color disabledText = Color(0xFF8C8C88);
  static const Color cardShadow = Color(0x0A000000);
}
