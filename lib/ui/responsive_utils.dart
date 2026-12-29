import 'package:flutter/material.dart';

/// Minimum touch target edge (logical pixels) used on mobile surfaces.
/// Matches Material's 48dp guidance closely while fitting the compact UI.
const double kMinTouchTarget = 44.0;

/// Whether the current UI should use touch-sized controls.
///
/// True on Android/iOS and on compact phone-width windows. Desktop windows use
/// dense pointer-sized controls.
bool isTouchLayout(BuildContext context) {
  final platform = Theme.of(context).platform;
  return MediaQuery.sizeOf(context).width < 600 ||
      platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS;
}

/// Whether the current viewport uses the mobile/compact shell (phone or medium
/// tablet under 960px). Large tablets (>= 960px) use the multi-pane workspace
/// shell while preserving touch targets via [isTouchLayout].
bool isMobileShellLayout(BuildContext context) {
  return MediaQuery.sizeOf(context).width < 960;
}
