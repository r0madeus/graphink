import 'dart:async';

import 'package:flutter/material.dart';

import '../../state/workspace_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';

/// Obsidian-style hover preview card for note links/rows.
class NoteHoverPreview extends StatefulWidget {
  const NoteHoverPreview({
    required this.controller,
    required this.notePath,
    required this.child,
    this.delay = const Duration(milliseconds: 350),
    super.key,
  });

  final WorkspaceController controller;
  final String notePath;
  final Widget child;
  final Duration delay;

  @override
  State<NoteHoverPreview> createState() => _NoteHoverPreviewState();
}

class _NoteHoverPreviewState extends State<NoteHoverPreview> {
  Timer? _timer;
  OverlayEntry? _entry;
  Offset _position = Offset.zero;

  @override
  void dispose() {
    _remove();
    super.dispose();
  }

  void _remove() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }

  void _showSoon() {
    _timer?.cancel();
    _timer = Timer(widget.delay, _showNow);
  }

  void _showNow() {
    if (!mounted || _entry != null) return;
    final note = widget.controller.snapshot.notes
        .where((item) => item.relativePath == widget.notePath)
        .firstOrNull;
    if (note == null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final screen = MediaQuery.sizeOf(context);
    const margin = 8.0;
    final cardWidth = (screen.width - margin * 2).clamp(0.0, 320.0);
    final cardMaxHeight = (screen.height - margin * 2).clamp(0.0, 260.0);
    if (cardWidth < 80 || cardMaxHeight < 80) return;
    final maxLeft = (screen.width - cardWidth - margin).clamp(
      margin,
      double.infinity,
    );
    final maxTop = (screen.height - cardMaxHeight - margin).clamp(
      margin,
      double.infinity,
    );
    final left = (_position.dx + 16).clamp(margin, maxLeft);
    final top = (_position.dy + 16).clamp(margin, maxTop);
    final preview = note.body.length > 900
        ? '${note.body.substring(0, 900)}…'
        : note.body;
    _entry = OverlayEntry(
      builder: (context) => Positioned(
        left: left,
        top: top,
        width: cardWidth,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: BoxConstraints(maxHeight: cardMaxHeight),
              padding: const EdgeInsets.all(AppTokens.space3),
              decoration: BoxDecoration(
                color: AppTokens.overlay,
                border: Border.all(color: AppTokens.borderStrong, width: 1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(
                        preview.trim().isEmpty
                            ? widget.notePath
                            : preview.trim(),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkSecondary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_entry!);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (event) {
        _position = event.position;
        _showSoon();
      },
      onHover: (event) {
        _position = event.position;
      },
      onExit: (_) => _remove(),
      child: widget.child,
    );
  }
}
