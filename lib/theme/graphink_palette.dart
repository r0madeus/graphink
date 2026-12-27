import 'package:flutter/material.dart';

/// Immutable 14-color design palette for Graphink.
///
/// Built-in presets and user-installed JSON themes (`<vault>/.graphink/themes/*.json`)
/// both map directly onto this palette so every surface, border, text style, and
/// graph canvas element stays consistent without CSS parsing overhead.
class GraphinkPalette {
  const GraphinkPalette({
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

  static const String systemThemeId = 'system';

  /// Default Neomodern (Monochrome + REC) dark palette.
  static const GraphinkPalette neomodernDark = GraphinkPalette(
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

  /// Warm editorial light monochrome + REC palette.
  static const GraphinkPalette paperLight = GraphinkPalette(
    id: 'paper-light',
    name: 'Paper Light',
    brightness: Brightness.light,
    canvas: Color(0xFFF7F6F2),
    surface: Color(0xFFEFECE6),
    elevated: Color(0xFFE5E1D8),
    overlay: Color(0xFFFFFFFF),
    border: Color(0xFFD6D1C6),
    borderStrong: Color(0xFFB8B1A2),
    inkPrimary: Color(0xFF161618),
    inkSecondary: Color(0xFF4F4F58),
    inkMuted: Color(0xFF7A7A84),
    accentPrimary: Color(0xFF161618),
    accentOnPrimary: Color(0xFFF7F6F2),
    signalRec: Color(0xFFD9383E),
    statusOk: Color(0xFF16A34A),
    statusWarn: Color(0xFFD97706),
    isBuiltIn: true,
  );

  /// Deep blue-slate dark palette for extended night reading.
  static const GraphinkPalette midnightInk = GraphinkPalette(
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

  static const List<GraphinkPalette> builtIns = <GraphinkPalette>[
    neomodernDark,
    paperLight,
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

  /// Parses a JSON theme file into a [GraphinkPalette], falling back to
  /// [paperLight] or [neomodernDark] for any omitted color keys.
  factory GraphinkPalette.fromJson(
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
    final base = brightness == Brightness.light ? paperLight : neomodernDark;

    final rawColors = json['colors'];
    final colors = rawColors is Map
        ? Map<String, dynamic>.from(rawColors)
        : const <String, dynamic>{};

    Color pick(String key, Color fallback) =>
        parseHexColor(colors[key]) ?? fallback;

    return GraphinkPalette(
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
