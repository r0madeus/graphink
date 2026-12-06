import 'package:flutter/material.dart';

/// Monochrome + REC design tokens.
///
/// All colors, spacing steps, border radii, typography sizes, and motion
/// durations are centralized here so UI widgets never embed raw hex values.
abstract final class AppTokens {
  // Surfaces and text (dark-first)
  static const Color canvas = Color(0xFF09090B);
  static const Color surface = Color(0xFF111114);
  static const Color elevated = Color(0xFF18181D);
  static const Color overlay = Color(0xFF141418);
  static const Color border = Color(0xFF27272C);
  static const Color borderStrong = Color(0xFF3A3A42);

  static const Color inkPrimary = Color(0xFFFAFAFA);
  static const Color inkSecondary = Color(0xFF9A9AA3);
  static const Color inkMuted = Color(0xFF63636B);

  // Accent and signal
  static const Color accentPrimary = Color(0xFFFAFAFA);
  static const Color accentOnPrimary = Color(0xFF09090B);
  static const Color signalRec = Color(0xFFE5484D);
  static const Color statusOk = Color(0xFF4ADE80);
  static const Color statusWarn = Color(0xFFF59E0B);

  // Spacing grid (4px base)
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space6 = 24;
  static const double space8 = 32;

  // Radii
  static const double radiusXs = 2;
  static const double radiusSm = 4;
  static const double radiusFull = 9999;

  // Typography scale
  static const double textKicker = 11;
  static const double textMeta = 12;
  static const double textBody = 13;
  static const double textSection = 15;
  static const double textPageTitle = 20;
  static const double textHero = 26;

  // Motion durations
  static const Duration motionMicro = Duration(milliseconds: 140);
  static const Duration motionPanel = Duration(milliseconds: 200);
}
