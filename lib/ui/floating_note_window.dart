import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';

/// Draggable, resizable in-app floating pop-out note window that stays pinned
/// above Graph, Canvas, or Bases views while you work.
class FloatingNoteWindow extends StatefulWidget {
  const FloatingNoteWindow({
    required this.note,
    required this.controller,
    required this.onClose,
    required this.onDockBack,
    super.key,
  });

  final NoteDocument note;
  final WorkspaceController controller;
  final VoidCallback onClose;
  final VoidCallback onDockBack;

  @override
  State<FloatingNoteWindow> createState() => _FloatingNoteWindowState();
}

class _FloatingNoteWindowState extends State<FloatingNoteWindow> {
  Offset _pos = const Offset(120, 80);
  Size _size = const Size(420, 340);

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final left = _pos.dx.clamp(12.0, (screen.width - 200).clamp(12.0, 4000.0));
    final top = _pos.dy.clamp(12.0, (screen.height - 140).clamp(12.0, 4000.0));

    return Positioned(
      left: left,
      top: top,
      width: _size.width,
      height: _size.height,
      child: Material(
        color: Colors.transparent,
        elevation: 12,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Container(
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.borderStrong, width: 1),
          ),
          child: Column(
            children: [
              GestureDetector(
                onPanUpdate: (d) => setState(() => _pos += d.delta),
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppTokens.radiusMd),
                    ),
                    border: Border(bottom: BorderSide(color: AppTokens.border)),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.pictureInPicture2,
                          size: 13, color: AppTokens.inkMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.note.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: 'Dock into tab',
                        child: InkWell(
                          onTap: widget.onDockBack,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              LucideIcons.panelRightOpen,
                              size: 13,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: 'Close pop-out',
                        child: InkWell(
                          onTap: widget.onClose,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              LucideIcons.x,
                              size: 13,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      padding: const EdgeInsets.all(AppTokens.space3),
                      child: SelectableText(
                        widget.note.body.isEmpty
                            ? widget.note.rawContent
                            : widget.note.body,
                        style: AppTheme.ui(
                          size: AppTokens.textBody,
                          height: 1.55,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: GestureDetector(
                        onPanUpdate: (d) => setState(() {
                          _size = Size(
                            (_size.width + d.delta.dx).clamp(260.0, 960.0),
                            (_size.height + d.delta.dy).clamp(180.0, 760.0),
                          );
                        }),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            LucideIcons.moveDiagonal2,
                            size: 12,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
