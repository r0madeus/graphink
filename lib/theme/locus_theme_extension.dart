import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'locus_palette.dart';

/// Proper Flutter [ThemeExtension] carrying the active [LocusPalette].
///
/// Widgets should read colors via `context.palette` so theme changes flow
/// through Flutter's inherited [Theme] and smoothly interpolate during
/// light/dark or custom theme transitions.
@immutable
class LocusThemeExtension extends ThemeExtension<LocusThemeExtension> {
  const LocusThemeExtension({required this.palette});

  final LocusPalette palette;

  @override
  LocusThemeExtension copyWith({LocusPalette? palette}) {
    return LocusThemeExtension(palette: palette ?? this.palette);
  }

  @override
  LocusThemeExtension lerp(
    covariant ThemeExtension<LocusThemeExtension>? other,
    double t,
  ) {
    if (other is! LocusThemeExtension) return this;
    final a = palette;
    final b = other.palette;
    return LocusThemeExtension(
      palette: LocusPalette(
        id: t < 0.5 ? a.id : b.id,
        name: t < 0.5 ? a.name : b.name,
        brightness: t < 0.5 ? a.brightness : b.brightness,
        canvas: Color.lerp(a.canvas, b.canvas, t) ?? b.canvas,
        surface: Color.lerp(a.surface, b.surface, t) ?? b.surface,
        elevated: Color.lerp(a.elevated, b.elevated, t) ?? b.elevated,
        overlay: Color.lerp(a.overlay, b.overlay, t) ?? b.overlay,
        border: Color.lerp(a.border, b.border, t) ?? b.border,
        borderStrong: Color.lerp(a.borderStrong, b.borderStrong, t) ?? b.borderStrong,
        inkPrimary: Color.lerp(a.inkPrimary, b.inkPrimary, t) ?? b.inkPrimary,
        inkSecondary: Color.lerp(a.inkSecondary, b.inkSecondary, t) ?? b.inkSecondary,
        inkMuted: Color.lerp(a.inkMuted, b.inkMuted, t) ?? b.inkMuted,
        accentPrimary:
            Color.lerp(a.accentPrimary, b.accentPrimary, t) ?? b.accentPrimary,
        accentOnPrimary:
            Color.lerp(a.accentOnPrimary, b.accentOnPrimary, t) ?? b.accentOnPrimary,
        signalRec: Color.lerp(a.signalRec, b.signalRec, t) ?? b.signalRec,
        statusOk: Color.lerp(a.statusOk, b.statusOk, t) ?? b.statusOk,
        statusWarn: Color.lerp(a.statusWarn, b.statusWarn, t) ?? b.statusWarn,
      ),
    );
  }
}

/// Convenience accessor for the active [LocusPalette] from [BuildContext].
extension LocusThemeContext on BuildContext {
  LocusPalette get palette =>
      Theme.of(this).extension<LocusThemeExtension>()?.palette ??
      AppTokens.palette;
}
