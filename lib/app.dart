import 'package:flutter/material.dart';

import 'state/workspace_controller.dart';
import 'theme/app_theme.dart';
import 'ui/workspace_shell.dart';

/// Root Graphink Flutter application widget.
class GraphinkApp extends StatefulWidget {
  const GraphinkApp({
    this.controller,
    super.key,
  });

  final WorkspaceController? controller;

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
    return MaterialApp(
      title: 'Graphink',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: WorkspaceShell(
        controller: _controller,
        autoCheckUpdates: _ownsController,
      ),
    );
  }
}
