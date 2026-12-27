import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/platform_window_chrome.dart';
import 'l10n/app_localizations.dart';
import 'state/workspace_controller.dart';
import 'theme/app_theme.dart';
import 'theme/app_tokens.dart';
import 'ui/workspace_shell.dart';

/// Root Graphink Flutter application widget.
class GraphinkApp extends StatefulWidget {
  const GraphinkApp({
    this.controller,
    this.locale,
    this.enableAmbientMotion = true,
    super.key,
  });

  final WorkspaceController? controller;

  /// Optional locale override (useful for tests).
  final Locale? locale;

  /// Enables gentle Obsidian-style ambient node sway on the graph canvas.
  final bool enableAmbientMotion;

  @override
  State<GraphinkApp> createState() => _GraphinkAppState();
}

class _GraphinkAppState extends State<GraphinkApp> {
  late final WorkspaceController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkspaceController();
    if (_ownsController) {
      _controller.restoreLastVault();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final palette = _controller.resolvePalette(platformBrightness);
        AppTokens.setPalette(palette);
        PlatformWindowChrome.apply(palette);
        return MaterialApp(
          title: 'Graphink',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.fromPalette(palette),
          locale: widget.locale ?? _controller.locale,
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
      },
    );
  }
}
