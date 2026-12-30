import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'locus_palette.dart';
import 'locus_theme_extension.dart';

/// Application theme implementing the Calm Paper design language:
/// spacious layout rhythm, concentric soft radii, whisper-quiet hairline
/// dividers, and layered directional elevation shadows.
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
    bool tabular = false,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontFamilyFallback: uiFontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppTokens.inkPrimary,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: tabular
          ? const <FontFeature>[FontFeature.tabularFigures()]
          : null,
    );
  }

  static TextStyle heading({
    double size = AppTokens.textPageTitle,
    Color? color,
    FontWeight weight = FontWeight.w700,
  }) {
    return ui(
      size: size,
      weight: weight,
      color: color ?? AppTokens.inkPrimary,
      letterSpacing: -0.02 * size,
    );
  }

  /// Soft multi-layer directional shadow for floating popovers, menus, and pills.
  static List<BoxShadow> floatingShadow([LocusPalette? palette]) {
    final p = palette ?? AppTokens.palette;
    return <BoxShadow>[
      BoxShadow(
        color: p.shadowColor.withValues(alpha: p.shadowColor.a * 0.55),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
      BoxShadow(
        color: p.shadowColor,
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ];
  }

  /// Deeper layered elevation shadow for centered modals and sheets.
  static List<BoxShadow> elevatedShadow([LocusPalette? palette]) {
    final p = palette ?? AppTokens.palette;
    return <BoxShadow>[
      BoxShadow(
        color: p.shadowColor.withValues(alpha: p.shadowColor.a * 0.5),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
      BoxShadow(
        color: p.shadowColor,
        blurRadius: 32,
        offset: const Offset(0, 14),
      ),
    ];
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
            outline: palette.borderSubtle,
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
            outline: palette.borderSubtle,
            outlineVariant: palette.borderStrong,
          );

    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      borderSide: BorderSide(color: palette.borderSubtle, width: 1),
    );

    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      borderSide: BorderSide(
        color: palette.accentPrimary.withValues(alpha: 0.8),
        width: 1.25,
      ),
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
      dividerColor: palette.borderSubtle,
      fontFamily: uiFontFamily,
      fontFamilyFallback: uiFontFallback,
      splashFactory: NoSplash.splashFactory,
      highlightColor: palette.hoverBg,
      hoverColor: palette.hoverBg,
      focusColor: palette.activeBg,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accentPrimary,
        selectionColor: palette.accentPrimary.withValues(
          alpha: isLight ? 0.20 : 0.26,
        ),
        selectionHandleColor: palette.accentPrimary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return 7;
          }
          return 4.5;
        }),
        radius: const Radius.circular(AppTokens.radiusFull),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged)) {
            return palette.inkSecondary.withValues(alpha: 0.6);
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.inkMuted.withValues(alpha: 0.55);
          }
          return palette.borderStrong.withValues(alpha: 0.45);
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
          return palette.borderStrong.withValues(alpha: 0.8);
        }),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        activeTrackColor: palette.accentPrimary,
        inactiveTrackColor: palette.borderStrong.withValues(alpha: 0.7),
        thumbColor: palette.accentPrimary,
        overlayColor: palette.accentPrimary.withValues(alpha: 0.14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        valueIndicatorColor: palette.overlay,
        valueIndicatorTextStyle: ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w600,
          color: palette.inkPrimary,
          tabular: true,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusXs - 1),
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
      textTheme: TextTheme(
        headlineMedium: heading(
          size: AppTokens.textHero,
          color: palette.inkPrimary,
        ),
        headlineSmall: heading(
          size: AppTokens.textPageTitle,
          color: palette.inkPrimary,
        ),
        titleMedium: heading(
          size: AppTokens.textSection,
          color: palette.inkPrimary,
          weight: FontWeight.w600,
        ),
        bodyMedium: ui(size: AppTokens.textBody, color: palette.inkPrimary),
        bodySmall: ui(size: AppTokens.textMeta, color: palette.inkSecondary),
        labelSmall: ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w500,
          color: palette.inkMuted,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.borderSubtle,
        thickness: 0.75,
        space: 1,
      ),
      iconTheme: IconThemeData(
        color: palette.inkSecondary,
        size: AppTokens.iconSm,
      ),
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
            horizontal: AppTokens.space4,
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
          side: BorderSide(color: palette.borderSubtle, width: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space4,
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
        elevation: 8,
        shadowColor: palette.shadowColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: BorderSide(color: palette.borderSubtle, width: 1),
        ),
        textStyle: ui(size: AppTokens.textMeta, color: palette.inkPrimary),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.overlay,
        elevation: 12,
        shadowColor: palette.shadowColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          side: BorderSide(color: palette.borderSubtle, width: 1),
        ),
        titleTextStyle: heading(
          size: AppTokens.textSection,
          color: palette.inkPrimary,
          weight: FontWeight.w600,
        ),
        contentTextStyle: ui(
          size: AppTokens.textBody,
          color: palette.inkSecondary,
          height: 1.5,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: palette.overlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(color: palette.borderSubtle, width: 1),
          boxShadow: floatingShadow(palette),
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
        horizontal: AppTokens.space4,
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
