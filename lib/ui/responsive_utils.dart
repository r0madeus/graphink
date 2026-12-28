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

/// Whether the current viewport uses the mobile shell (phone or tablet).
bool isMobileShellLayout(BuildContext context) {
  final platform = Theme.of(context).platform;
  return MediaQuery.sizeOf(context).width < 960 ||
      platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS;
}
