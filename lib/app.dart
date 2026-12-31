import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/platform_window_chrome.dart';
import 'l10n/app_localizations.dart';
import 'state/workspace_controller.dart';
import 'theme/app_theme.dart';
import 'theme/app_tokens.dart';
import 'theme/locus_palette.dart';
import 'ui/workspace_shell.dart';

/// Root Locus Flutter application widget.
class LocusApp extends StatefulWidget {
  const LocusApp({
    this.controller,
    this.locale,
    this.enableAmbientMotion = false,
    super.key,
  });

  final WorkspaceController? controller;

  /// Optional locale override (useful for tests).
  final Locale? locale;

  /// Enables gentle Obsidian-style ambient node sway on the graph canvas.
  /// Disabled by default to avoid idle GPU/CPU wakeups (K34).
  final bool enableAmbientMotion;

  @override
  State<LocusApp> createState() => _LocusAppState();
}

class _LocusAppState extends State<LocusApp> {
  late final WorkspaceController _controller;
  late final bool _ownsController;
  Brightness _platformBrightness = Brightness.dark;
  String? _lastThemeKey;
  Locale? _lastLocale;
  ThemeData? _cachedTheme;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkspaceController();
    _controller.addListener(_onControllerChanged);
    if (_ownsController) {
      _controller.restoreLastVault();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  String _paletteSignature(LocusPalette p) =>
      '${p.id}|${p.brightness.name}|${p.canvas.toARGB32()}|${p.surface.toARGB32()}|${p.accentPrimary.toARGB32()}|${p.inkPrimary.toARGB32()}';

  void _onControllerChanged() {
    final palette = _controller.resolvePalette(_platformBrightness);
    final key = _paletteSignature(palette);
    final locale = widget.locale ?? _controller.locale;
    if (key != _lastThemeKey || locale != _lastLocale) {
      setState(() {
        _lastThemeKey = key;
        _lastLocale = locale;
        _cachedTheme = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _platformBrightness = MediaQuery.platformBrightnessOf(context);
    final palette = _controller.resolvePalette(_platformBrightness);
    final key = _paletteSignature(palette);
    final locale = widget.locale ?? _controller.locale;
    if (_cachedTheme == null || _lastThemeKey != key) {
      _lastThemeKey = key;
      _lastLocale = locale;
      AppTokens.setPalette(palette);
      PlatformWindowChrome.apply(palette);
      _cachedTheme = AppTheme.fromPalette(palette);
    }
    return MaterialApp(
      title: 'Locus',
      debugShowCheckedModeBanner: false,
      theme: _cachedTheme,
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: WorkspaceShell(
        controller: _controller,
        autoCheckUpdates: _ownsController,
        enableAmbientMotion: widget.enableAmbientMotion,
      ),
    );
  }
}
