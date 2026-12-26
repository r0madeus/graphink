import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// Application theme implementing the Sharp-Contrast Instrument (Monochrome + REC)
/// design language without decorative shadows, glassmorphism, or gradients.
abstract final class AppTheme {
  static const String uiFontFamily = 'Plus Jakarta Sans';
  static const String monoFontFamily = 'JetBrains Mono';

  static const List<String> uiFontFallback = <String>[
    'Inter',
    'Segoe UI',
    'Roboto',
    'Noto Sans',
    'sans-serif',
  ];

  static const List<String> monoFontFallback = <String>[
    'Cascadia Mono',
    'Fira Code',
    'Roboto Mono',
    'monospace',
  ];

  static TextStyle mono({
    double size = AppTokens.textMeta,
    FontWeight weight = FontWeight.w500,
    Color color = AppTokens.inkSecondary,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: monoFontFamily,
      fontFamilyFallback: monoFontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  static TextStyle ui({
    double size = AppTokens.textBody,
    FontWeight weight = FontWeight.w400,
    Color color = AppTokens.inkPrimary,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontFamilyFallback: uiFontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextStyle heading({
    double size = AppTokens.textPageTitle,
    Color color = AppTokens.inkPrimary,
  }) {
    return ui(
      size: size,
      weight: FontWeight.w700,
      color: color,
      letterSpacing: -0.02 * size,
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      surface: AppTokens.canvas,
      surfaceContainerLowest: AppTokens.canvas,
      surfaceContainerLow: AppTokens.surface,
      surfaceContainer: AppTokens.surface,
      surfaceContainerHigh: AppTokens.elevated,
      surfaceContainerHighest: AppTokens.overlay,
      primary: AppTokens.accentPrimary,
      onPrimary: AppTokens.accentOnPrimary,
      secondary: AppTokens.inkSecondary,
      onSecondary: AppTokens.canvas,
      error: AppTokens.signalRec,
      onError: AppTokens.inkPrimary,
      onSurface: AppTokens.inkPrimary,
      onSurfaceVariant: AppTokens.inkSecondary,
      outline: AppTokens.border,
      outlineVariant: AppTokens.borderStrong,
    );

    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      borderSide: const BorderSide(color: AppTokens.border, width: 1),
    );

    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      borderSide: const BorderSide(color: AppTokens.borderStrong, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppTokens.canvas,
      canvasColor: AppTokens.canvas,
      cardColor: AppTokens.surface,
      dividerColor: AppTokens.border,
      fontFamily: uiFontFamily,
      fontFamilyFallback: uiFontFallback,
      splashFactory: NoSplash.splashFactory,
      highlightColor: AppTokens.elevated,
      hoverColor: AppTokens.elevated,
      focusColor: AppTokens.borderStrong,
      textTheme: TextTheme(
        headlineMedium: heading(size: AppTokens.textHero),
        headlineSmall: heading(size: AppTokens.textPageTitle),
        titleMedium: heading(size: AppTokens.textSection),
        bodyMedium: ui(size: AppTokens.textBody, color: AppTokens.inkPrimary),
        bodySmall: ui(size: AppTokens.textMeta, color: AppTokens.inkSecondary),
        labelSmall: mono(
          size: AppTokens.textKicker,
          color: AppTokens.inkMuted,
          letterSpacing: 0.6,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppTokens.border,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: AppTokens.inkSecondary, size: 16),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: AppTokens.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        hintStyle: ui(size: AppTokens.textBody, color: AppTokens.inkMuted),
        border: baseBorder,
        enabledBorder: baseBorder,
        focusedBorder: focusedBorder,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppTokens.accentPrimary,
          foregroundColor: AppTokens.accentOnPrimary,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          ),
          textStyle: ui(
            size: AppTokens.textMeta,
            weight: FontWeight.w600,
            color: AppTokens.accentOnPrimary,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTokens.inkPrimary,
          backgroundColor: AppTokens.surface,
          elevation: 0,
          shadowColor: Colors.transparent,
          side: const BorderSide(color: AppTokens.border, width: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          ),
          textStyle: ui(
            size: AppTokens.textMeta,
            weight: FontWeight.w500,
            color: AppTokens.inkPrimary,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          border: Border.all(color: AppTokens.borderStrong, width: 1),
        ),
        textStyle: mono(
          size: AppTokens.textKicker,
          color: AppTokens.inkPrimary,
        ),
      ),
    );
  }
}
