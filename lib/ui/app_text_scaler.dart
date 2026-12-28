import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Combines the platform/system text scaling with Locus's in-app font scale.
///
/// The system scaler is applied first (preserving Android's non-linear text
/// scaling) and the user's in-app font scale is multiplied on top. The final
/// scaled size is clamped to a safe range so the UI remains usable while still
/// honoring accessibility settings.
class AppTextScaler extends TextScaler {
  const AppTextScaler({
    required this.system,
    required this.userScale,
    this.minScale = 0.85,
    this.maxScale = 2.0,
  });

  final TextScaler system;
  final double userScale;
  final double minScale;
  final double maxScale;

  @override
  double scale(double fontSize) {
    final scaled = system.scale(fontSize * userScale);
    final minSize = fontSize * minScale;
    final maxSize = fontSize * maxScale;
    return math.min(math.max(scaled, minSize), maxSize);
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppTextScaler &&
            other.system == system &&
            other.userScale == userScale &&
            other.minScale == minScale &&
            other.maxScale == maxScale;
  }

  @override
  int get hashCode => Object.hash(system, userScale, minScale, maxScale);
}
