import 'package:flutter/material.dart';

/// Immutable 14-color design palette for Locus.
///
/// Built-in presets and user-installed JSON themes (`<vault>/.locus/themes/*.json`)
/// both map directly onto this palette so every surface, border, text style, and
/// graph canvas element stays consistent without CSS parsing overhead.
class LocusPalette {
  const LocusPalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.elevated,
    required this.overlay,
    required this.border,
    required this.borderStrong,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.accentPrimary,
    required this.accentOnPrimary,
    required this.signalRec,
    required this.statusOk,
    required this.statusWarn,
    this.isBuiltIn = false,
  });

  final String id;
  final String name;
  final Brightness brightness;
  final Color canvas;
  final Color surface;
  final Color elevated;
  final Color overlay;
  final Color border;
  final Color borderStrong;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color accentPrimary;
  final Color accentOnPrimary;
  final Color signalRec;
  final Color statusOk;
  final Color statusWarn;
  final bool isBuiltIn;

  /// Warm, readable highlight background for search matches (never error red).
  Color get highlightBg => brightness == Brightness.light
      ? statusWarn.withValues(alpha: 0.24)
      : statusWarn.withValues(alpha: 0.22);

  /// Distinct surface for inline and fenced code blocks that always contrasts
  /// with [canvas] in both full-tab and drawer modes.
  Color get codeBg => brightness == Brightness.light ? surface : elevated;

  /// Subtle hover tint for rows, tabs, and icon buttons.
  Color get hoverBg => elevated.withValues(alpha: 0.72);

  /// Subtle active/selected surface tint.
  Color get activeBg => accentPrimary.withValues(
    alpha: brightness == Brightness.light ? 0.12 : 0.16,
  );

  /// Subtle elevation shadow for floating popovers and modals.
  Color get shadowColor => Colors.black.withValues(
    alpha: brightness == Brightness.light ? 0.10 : 0.34,
  );

  static const String systemThemeId = 'system';

  /// Default Calm Paper (Obsidian Minimal-inspired) low-strain dark palette.
  static const LocusPalette calmPaperDark = LocusPalette(
    id: 'calm-paper-dark',
    name: 'Calm Paper Dark',
    brightness: Brightness.dark,
    canvas: Color(0xFF1B1B1D),
    surface: Color(0xFF141416),
    elevated: Color(0xFF232327),
    overlay: Color(0xFF1E1E22),
    border: Color(0xFF28282D),
    borderStrong: Color(0xFF3A3A42),
    inkPrimary: Color(0xFFE8E8EC),
    inkSecondary: Color(0xFF9E9EA8),
    inkMuted: Color(0xFF6B6B76),
    accentPrimary: Color(0xFF9A7BFF),
    accentOnPrimary: Color(0xFF141416),
    signalRec: Color(0xFFE55353),
    statusOk: Color(0xFF4ADE80),
    statusWarn: Color(0xFFF59E0B),
    isBuiltIn: true,
  );

  /// Clean, borderless light paper palette.
  static const LocusPalette paperLight = LocusPalette(
    id: 'paper-light',
    name: 'Paper Light',
    brightness: Brightness.light,
    canvas: Color(0xFFFFFFFF),
    surface: Color(0xFFF6F6F5),
    elevated: Color(0xFFECECE9),
    overlay: Color(0xFFFFFFFF),
    border: Color(0xFFE6E6E2),
    borderStrong: Color(0xFFCCCBC4),
    inkPrimary: Color(0xFF1C1C1E),
    inkSecondary: Color(0xFF5A5A64),
    inkMuted: Color(0xFF8A8A94),
    accentPrimary: Color(0xFF7056D6),
    accentOnPrimary: Color(0xFFFFFFFF),
    signalRec: Color(0xFFD9383E),
    statusOk: Color(0xFF16A34A),
    statusWarn: Color(0xFFD97706),
    isBuiltIn: true,
  );

  /// High-contrast Neomodern (Monochrome + REC) dark palette.
  static const LocusPalette neomodernDark = LocusPalette(
    id: 'neomodern-dark',
    name: 'Neomodern Dark',
    brightness: Brightness.dark,
    canvas: Color(0xFF09090B),
    surface: Color(0xFF111114),
    elevated: Color(0xFF18181D),
    overlay: Color(0xFF141418),
    border: Color(0xFF27272C),
    borderStrong: Color(0xFF3A3A42),
    inkPrimary: Color(0xFFFAFAFA),
    inkSecondary: Color(0xFF9A9AA3),
    inkMuted: Color(0xFF63636B),
    accentPrimary: Color(0xFFFAFAFA),
    accentOnPrimary: Color(0xFF09090B),
    signalRec: Color(0xFFE5484D),
    statusOk: Color(0xFF4ADE80),
    statusWarn: Color(0xFFF59E0B),
    isBuiltIn: true,
  );

  /// Deep blue-slate dark palette for extended night reading.
  static const LocusPalette midnightInk = LocusPalette(
    id: 'midnight-ink',
    name: 'Midnight Ink',
    brightness: Brightness.dark,
    canvas: Color(0xFF0B101B),
    surface: Color(0xFF111827),
    elevated: Color(0xFF1A2438),
    overlay: Color(0xFF131C2E),
    border: Color(0xFF24324B),
    borderStrong: Color(0xFF364A6E),
    inkPrimary: Color(0xFFF1F5F9),
    inkSecondary: Color(0xFF94A3B8),
    inkMuted: Color(0xFF64748B),
    accentPrimary: Color(0xFF38BDF8),
    accentOnPrimary: Color(0xFF0B101B),
    signalRec: Color(0xFFF43F5E),
    statusOk: Color(0xFF34D399),
    statusWarn: Color(0xFFFBBF24),
    isBuiltIn: true,
  );

  static const LocusPalette defaultDark = calmPaperDark;

  static const List<LocusPalette> builtIns = <LocusPalette>[
    calmPaperDark,
    paperLight,
    neomodernDark,
    midnightInk,
  ];

  /// Parses `#RRGGBB` or `#AARRGGBB` hex color strings.
  static Color? parseHexColor(Object? raw) {
    if (raw is! String) return null;
    final cleaned = raw.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      return value == null ? null : Color(value);
    }
    if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      return value == null ? null : Color(value);
    }
    return null;
  }

  static String toHexColor(Color color) {
    final argb = color.toARGB32();
    final rgb = argb & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  /// Parses a JSON theme file into a [LocusPalette], falling back to
  /// [paperLight] or [defaultDark] for any omitted color keys.
  factory LocusPalette.fromJson(
    Map<String, dynamic> json, {
    String? fallbackId,
  }) {
    final rawId = (json['id']?.toString() ?? fallbackId ?? '').trim();
    if (rawId.isEmpty ||
        !RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(rawId) ||
        rawId == systemThemeId) {
      throw FormatException('Invalid theme id: "$rawId"');
    }
    final rawName = (json['name']?.toString() ?? rawId).trim();
    final rawBrightness = (json['brightness']?.toString() ?? 'dark')
        .trim()
        .toLowerCase();
    final brightness = rawBrightness == 'light'
        ? Brightness.light
        : Brightness.dark;
    final base = brightness == Brightness.light ? paperLight : defaultDark;

    final rawColors = json['colors'];
    final colors = rawColors is Map
        ? Map<String, dynamic>.from(rawColors)
        : const <String, dynamic>{};

    Color pick(String key, Color fallback) =>
        parseHexColor(colors[key]) ?? fallback;

    return LocusPalette(
      id: rawId,
      name: rawName.isEmpty ? rawId : rawName,
      brightness: brightness,
      canvas: pick('canvas', base.canvas),
      surface: pick('surface', base.surface),
      elevated: pick('elevated', base.elevated),
      overlay: pick('overlay', base.overlay),
      border: pick('border', base.border),
      borderStrong: pick('borderStrong', base.borderStrong),
      inkPrimary: pick('inkPrimary', base.inkPrimary),
      inkSecondary: pick('inkSecondary', base.inkSecondary),
      inkMuted: pick('inkMuted', base.inkMuted),
      accentPrimary: pick('accentPrimary', base.accentPrimary),
      accentOnPrimary: pick('accentOnPrimary', base.accentOnPrimary),
      signalRec: pick('signalRec', base.signalRec),
      statusOk: pick('statusOk', base.statusOk),
      statusWarn: pick('statusWarn', base.statusWarn),
      isBuiltIn: false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'brightness': brightness == Brightness.light ? 'light' : 'dark',
    'colors': <String, String>{
      'canvas': toHexColor(canvas),
      'surface': toHexColor(surface),
      'elevated': toHexColor(elevated),
      'overlay': toHexColor(overlay),
      'border': toHexColor(border),
      'borderStrong': toHexColor(borderStrong),
      'inkPrimary': toHexColor(inkPrimary),
      'inkSecondary': toHexColor(inkSecondary),
      'inkMuted': toHexColor(inkMuted),
      'accentPrimary': toHexColor(accentPrimary),
      'accentOnPrimary': toHexColor(accentOnPrimary),
      'signalRec': toHexColor(signalRec),
      'statusOk': toHexColor(statusOk),
      'statusWarn': toHexColor(statusWarn),
    },
  };
}
