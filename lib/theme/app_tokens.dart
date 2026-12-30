import 'package:flutter/material.dart';

import 'locus_palette.dart';

/// Design tokens for Locus.
///
/// Colors read from the active [LocusPalette] so switching built-in or
/// custom JSON themes updates every widget and custom painter dynamically.
/// Spacing, radii, typography scale, and motion durations remain compile-time
/// constants.
abstract final class AppTokens {
  static LocusPalette _palette = LocusPalette.defaultDark;

  static LocusPalette get palette => _palette;

  static void setPalette(LocusPalette next) {
    _palette = next;
  }

  // Surfaces and text (backed by active palette)
  static Color get canvas => _palette.canvas;
  static Color get surface => _palette.surface;
  static Color get elevated => _palette.elevated;
  static Color get overlay => _palette.overlay;
  static Color get border => _palette.border;
  static Color get borderSubtle => _palette.borderSubtle;
  static Color get borderStrong => _palette.borderStrong;

  static Color get inkPrimary => _palette.inkPrimary;
  static Color get inkSecondary => _palette.inkSecondary;
  static Color get inkMuted => _palette.inkMuted;

  // Accent and signal
  static Color get accentPrimary => _palette.accentPrimary;
  static Color get accentOnPrimary => _palette.accentOnPrimary;
  static Color get signalRec => _palette.signalRec;
  static Color get statusOk => _palette.statusOk;
  static Color get statusWarn => _palette.statusWarn;
  static Color get highlightBg => _palette.highlightBg;
  static Color get codeBg => _palette.codeBg;
  static Color get hoverBg => _palette.hoverBg;
  static Color get activeBg => _palette.activeBg;
  static Color get shadowColor => _palette.shadowColor;
  static Color get scrimColor => _palette.scrimColor;

  static Color cardTint(String key) => _palette.cardTint(key);
  static Color canvasSwatch(String key) => _palette.canvasSwatch(key);

  // Unified layout geometry
  static const double topBarHeight = 44;
  static const double mobileTopBarHeight = 52;
  static const double statusBarHeight = 28;
  static const double ribbonWidth = 46;
  static const double modalHeaderHeight = 52;

  // Spacing grid (4px base)
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double space8 = 32;

  // Radii (concentric, calm modern geometry — outer = inner + padding)
  static const double radiusXs = 6;
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusFull = 9999;

  // Optical icon scale (4 crisp tiers — avoids fractional stroke blur)
  static const double iconXs = 14;
  static const double iconSm = 16;
  static const double iconMd = 18;
  static const double iconLg = 24;

  // Typography scale
  static const double textKicker = 11.5;
  static const double textMeta = 12.5;
  static const double textBody = 14;
  static const double textSection = 15.5;
  static const double textEditorDesktop = 15.5;
  static const double textEditorMobile = 16;
  static const double editorLineHeight = 1.68;
  static const double textPageTitle = 20;
  static const double textHero = 26;
  static const double textDocumentTitle = 28;

  // Motion durations & curves
  static const Duration motionMicro = Duration(milliseconds: 140);
  static const Duration motionModal = Duration(milliseconds: 180);
  static const Duration motionPanel = Duration(milliseconds: 220);
  static const Curve curveStandard = Curves.easeOutCubic;
  static const Curve curveEmphasized = Curves.easeOutQuart;

  static Duration duration(Duration base, {bool reducedMotion = false}) =>
      reducedMotion ? Duration.zero : base;
}
