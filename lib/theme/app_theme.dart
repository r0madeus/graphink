import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'locus_palette.dart';
import 'locus_theme_extension.dart';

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
    Color? color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: monoFontFamily,
      fontFamilyFallback: monoFontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppTokens.inkSecondary,
      letterSpacing: letterSpacing,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  static TextStyle ui({
    double size = AppTokens.textBody,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontFamilyFallback: uiFontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppTokens.inkPrimary,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextStyle heading({
    double size = AppTokens.textPageTitle,
    Color? color,
  }) {
    return ui(
      size: size,
      weight: FontWeight.w700,
      color: color ?? AppTokens.inkPrimary,
      letterSpacing: -0.02 * size,
    );
  }

  static ThemeData dark() => fromPalette(LocusPalette.defaultDark);

  static ThemeData fromPalette(LocusPalette palette) {
    final isLight = palette.brightness == Brightness.light;
    final colorScheme = isLight
        ? ColorScheme.light(
            surface: palette.canvas,
            surfaceContainerLowest: palette.canvas,
            surfaceContainerLow: palette.surface,
            surfaceContainer: palette.surface,
            surfaceContainerHigh: palette.elevated,
            surfaceContainerHighest: palette.overlay,
            primary: palette.accentPrimary,
            onPrimary: palette.accentOnPrimary,
            secondary: palette.inkSecondary,
            onSecondary: palette.canvas,
            error: palette.signalRec,
            onError: palette.overlay,
            onSurface: palette.inkPrimary,
            onSurfaceVariant: palette.inkSecondary,
            outline: palette.border,
            outlineVariant: palette.borderStrong,
          )
        : ColorScheme.dark(
            surface: palette.canvas,
            surfaceContainerLowest: palette.canvas,
            surfaceContainerLow: palette.surface,
            surfaceContainer: palette.surface,
            surfaceContainerHigh: palette.elevated,
            surfaceContainerHighest: palette.overlay,
            primary: palette.accentPrimary,
            onPrimary: palette.accentOnPrimary,
            secondary: palette.inkSecondary,
            onSecondary: palette.canvas,
            error: palette.signalRec,
            onError: palette.inkPrimary,
            onSurface: palette.inkPrimary,
            onSurfaceVariant: palette.inkSecondary,
            outline: palette.border,
            outlineVariant: palette.borderStrong,
          );

    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      borderSide: BorderSide(color: palette.border, width: 1),
    );

    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      borderSide: BorderSide(color: palette.borderStrong, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      extensions: <ThemeExtension<dynamic>>[
        LocusThemeExtension(palette: palette),
      ],
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.canvas,
      canvasColor: palette.canvas,
      cardColor: palette.surface,
      dividerColor: palette.border.withValues(alpha: 0.7),
      fontFamily: uiFontFamily,
      fontFamilyFallback: uiFontFallback,
      splashFactory: NoSplash.splashFactory,
      highlightColor: palette.elevated.withValues(alpha: 0.5),
      hoverColor: palette.hoverBg,
      focusColor: palette.borderStrong,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accentPrimary,
        selectionColor: palette.accentPrimary.withValues(
          alpha: isLight ? 0.22 : 0.28,
        ),
        selectionHandleColor: palette.accentPrimary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return 7;
          }
          return 5;
        }),
        radius: const Radius.circular(AppTokens.radiusFull),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged)) {
            return palette.inkSecondary.withValues(alpha: 0.65);
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.inkMuted.withValues(alpha: 0.65);
          }
          return palette.borderStrong.withValues(alpha: 0.55);
        }),
        trackVisibility: const WidgetStatePropertyAll(false),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
      ),
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        trackOutlineWidth: const WidgetStatePropertyAll(0),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accentOnPrimary;
          }
          return palette.inkSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accentPrimary;
          }
          return palette.borderStrong;
        }),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 2.5,
        activeTrackColor: palette.accentPrimary,
        inactiveTrackColor: palette.borderStrong,
        thumbColor: palette.accentPrimary,
        overlayColor: palette.accentPrimary.withValues(alpha: 0.14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
        valueIndicatorColor: palette.overlay,
        valueIndicatorTextStyle: mono(
          size: AppTokens.textKicker,
          color: palette.inkPrimary,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusXs),
        ),
        side: BorderSide(color: palette.borderStrong, width: 1.25),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accentPrimary;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(palette.accentOnPrimary),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.inkPrimary,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          textStyle: ui(
            size: AppTokens.textMeta,
            weight: FontWeight.w500,
            color: palette.inkPrimary,
          ),
        ),
      ),
      textTheme: TextTheme(
        headlineMedium: heading(size: AppTokens.textHero, color: palette.inkPrimary),
        headlineSmall: heading(size: AppTokens.textPageTitle, color: palette.inkPrimary),
        titleMedium: heading(size: AppTokens.textSection, color: palette.inkPrimary),
        bodyMedium: ui(size: AppTokens.textBody, color: palette.inkPrimary),
        bodySmall: ui(size: AppTokens.textMeta, color: palette.inkSecondary),
        labelSmall: mono(
          size: AppTokens.textKicker,
          color: palette.inkMuted,
          letterSpacing: 0.5,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border.withValues(alpha: 0.65),
        thickness: 0.75,
        space: 1,
      ),
      iconTheme: IconThemeData(color: palette.inkSecondary, size: 16),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: palette.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2 + 2,
        ),
        hintStyle: ui(size: AppTokens.textBody, color: palette.inkMuted),
        border: baseBorder,
        enabledBorder: baseBorder,
        focusedBorder: focusedBorder,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accentPrimary,
          foregroundColor: palette.accentOnPrimary,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3 + 2,
            vertical: AppTokens.space2 + 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          textStyle: ui(
            size: AppTokens.textMeta,
            weight: FontWeight.w600,
            color: palette.accentOnPrimary,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.inkPrimary,
          backgroundColor: palette.surface,
          elevation: 0,
          shadowColor: Colors.transparent,
          side: BorderSide(color: palette.border, width: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3 + 2,
            vertical: AppTokens.space2 + 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          textStyle: ui(
            size: AppTokens.textMeta,
            weight: FontWeight.w500,
            color: palette.inkPrimary,
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.overlay,
        elevation: 6,
        shadowColor: palette.shadowColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: BorderSide(color: palette.border, width: 1),
        ),
        textStyle: ui(size: AppTokens.textBody, color: palette.inkPrimary),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.overlay,
        elevation: 8,
        shadowColor: palette.shadowColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: BorderSide(color: palette.border, width: 1),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.overlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(color: palette.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.shadowColor,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        textStyle: ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w500,
          color: palette.inkPrimary,
        ),
      ),
    );
  }

  /// Consistent destructive action button style (delete/remove confirmations).
  static ButtonStyle destructiveButtonStyle([LocusPalette? palette]) {
    final p = palette ?? AppTokens.palette;
    return FilledButton.styleFrom(
      backgroundColor: p.signalRec,
      foregroundColor: const Color(0xFFFFFFFF),
      elevation: 0,
      shadowColor: Colors.transparent,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3 + 2,
        vertical: AppTokens.space2 + 2,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      textStyle: ui(
        size: AppTokens.textMeta,
        weight: FontWeight.w600,
        color: const Color(0xFFFFFFFF),
      ),
    );
  }
}
