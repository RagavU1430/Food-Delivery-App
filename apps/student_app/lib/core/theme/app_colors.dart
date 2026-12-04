import 'package:flutter/material.dart';

/// Design tokens unified between PRD Section 7.1 and Stitch "PG Food Mobile UI".
class AppColors {
  const AppColors._();

  // Brand & Surfaces (Stitch Tailwind Config)
  static const Color primary = Color(0xFFE1A729); // primary-container
  static const Color primaryDark = Color(0xFF7C5800); // primary
  static const Color primaryTint = Color(0xFFFCF6E8);
  static const Color primaryFixed = Color(0xFFFFDEA7);
  static const Color onPrimaryFixed = Color(0xFF271900);
  static const Color onPrimaryFixedVariant = Color(0xFF5E4200);
  static const Color onPrimaryContainer = Color(0xFF5A3F00);

  static const Color background = Color(0xFFFCF9F8); // surface / background
  static const Color surface = background;
  static const Color cardSurface = Color(0xFFFFFFFF); // surface-container-lowest
  static const Color surfaceAlt = Color(0xFFF6F3F2); // surface-container-low
  static const Color surfaceContainer = Color(0xFFF0EDED);
  static const Color surfaceContainerHigh = Color(0xFFEAE7E7);
  static const Color surfaceContainerHighest = Color(0xFFE5E2E1);
  static const Color secondaryContainer = Color(0xFFE8E2D4);
  static const Color onSecondaryContainer = Color(0xFF686459);

  // Typography & Borders
  static const Color textPrimary = Color(0xFF1B1C1C); // on-surface / on-background
  static const Color textSecondary = Color(0xFF615E54); // secondary
  static const Color onSurfaceVariant = Color(0xFF504534);
  static const Color outline = Color(0xFF827562);
  static const Color border = Color(0xFFD4C4AE); // outline-variant
  static const Color outlineVariant = border;

  // Semantic & Dietary
  static const Color success = Color(0xFF006E2F); // tertiary
  static const Color successLight = Color(0xFF2BCA62); // tertiary-container
  static const Color onSuccessContainer = Color(0xFF004F20);
  static const Color error = Color(0xFFBA1A1A);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF93000A);
  static const Color warning = Color(0xFFED6C02);

  // Nutritional Macros (Stitch DESIGN.md)
  static const Color macroProtein = Color(0xFF3B82F6);
  static const Color macroCarbs = Color(0xFFF97316);
  static const Color macroFat = Color(0xFF10B981);

  static const Color disabledBg = Color(0xFFEAEAE6);
  static const Color disabledText = Color(0xFF8C8C88);
  static const Color cardShadow = Color(0x0A000000);
}
