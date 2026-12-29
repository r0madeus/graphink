import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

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
  Timer? _showTimer;
  Timer? _hideTimer;
  OverlayEntry? _entry;
  Offset _position = Offset.zero;
  bool _hoveringCard = false;

  @override
  void dispose() {
    _remove();
    super.dispose();
  }

  void _remove() {
    _showTimer?.cancel();
    _showTimer = null;
    _hideTimer?.cancel();
    _hideTimer = null;
    _hoveringCard = false;
    _entry?.remove();
    _entry = null;
  }

  void _showSoon() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_entry != null) return;
    _showTimer?.cancel();
    _showTimer = Timer(widget.delay, _showNow);
  }

  void _scheduleHide() {
    _showTimer?.cancel();
    _showTimer = null;
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 120), () {
      if (!_hoveringCard) {
        _remove();
      }
    });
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
    final cardWidth = (screen.width - margin * 2).clamp(0.0, 340.0);
    final cardMaxHeight = (screen.height - margin * 2).clamp(0.0, 280.0);
    if (cardWidth < 80 || cardMaxHeight < 80) return;
    final maxLeft = (screen.width - cardWidth - margin).clamp(
      margin,
      double.infinity,
    );
    final maxTop = (screen.height - cardMaxHeight - margin).clamp(
      margin,
      double.infinity,
    );
    final left = (_position.dx + 14).clamp(margin, maxLeft);
    final top = (_position.dy + 14).clamp(margin, maxTop);
    final preview = note.body.length > 1400
        ? '${note.body.substring(0, 1400)}…'
        : note.body;
    final bodyStyle = AppTheme.ui(
      size: AppTokens.textMeta,
      color: AppTokens.inkSecondary,
      height: 1.5,
    );
    _entry = OverlayEntry(
      builder: (context) => Positioned(
        left: left,
        top: top,
        width: cardWidth,
        child: MouseRegion(
          onEnter: (_) {
            _hoveringCard = true;
            _hideTimer?.cancel();
            _hideTimer = null;
          },
          onExit: (_) {
            _hoveringCard = false;
            _scheduleHide();
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: BoxConstraints(maxHeight: cardMaxHeight),
              padding: const EdgeInsets.all(AppTokens.space3),
              decoration: BoxDecoration(
                color: AppTokens.overlay,
                border: Border.all(color: AppTokens.borderStrong, width: 1),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                boxShadow: [
                  BoxShadow(
                    color: AppTokens.shadowColor,
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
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
                      size: AppTokens.textBody,
                      weight: FontWeight.w700,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Divider(height: 1, color: AppTokens.border),
                  const SizedBox(height: AppTokens.space2),
                  Flexible(
                    child: SingleChildScrollView(
                      child: MarkdownBody(
                        data: preview.trim().isEmpty
                            ? widget.notePath
                            : preview.trim(),
                        styleSheet: MarkdownStyleSheet(
                          p: bodyStyle,
                          h1: AppTheme.ui(
                            size: AppTokens.textSection,
                            weight: FontWeight.w700,
                            color: AppTokens.inkPrimary,
                          ),
                          h2: AppTheme.ui(
                            size: AppTokens.textBody,
                            weight: FontWeight.w600,
                            color: AppTokens.inkPrimary,
                          ),
                          h3: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w600,
                            color: AppTokens.inkPrimary,
                          ),
                          code: AppTheme.mono(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkPrimary,
                          ).copyWith(backgroundColor: AppTokens.codeBg),
                          blockquoteDecoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(
                                color: AppTokens.accentPrimary,
                                width: 2,
                              ),
                            ),
                          ),
                          a: bodyStyle.copyWith(color: AppTokens.accentPrimary),
                          listBullet: bodyStyle,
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
      onExit: (_) => _scheduleHide(),
      child: widget.child,
    );
  }
}
