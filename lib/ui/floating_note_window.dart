import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';

/// Draggable, resizable in-app floating pop-out note window that renders
/// formatted Markdown and stays pinned above Graph, Canvas, or Bases views.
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
  Size _size = const Size(440, 380);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final screen = MediaQuery.sizeOf(context);
    final maxW = (screen.width - 24).clamp(260.0, 960.0);
    final maxH = (screen.height - 24).clamp(180.0, 760.0);
    final width = _size.width.clamp(260.0, maxW);
    final height = _size.height.clamp(180.0, maxH);
    final maxLeft = (screen.width - width - 12).clamp(12.0, 4000.0);
    final maxTop = (screen.height - height - 12).clamp(12.0, 4000.0);
    final left = _pos.dx.clamp(12.0, maxLeft);
    final top = _pos.dy.clamp(12.0, maxTop);

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Container(
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
            boxShadow: AppTheme.elevatedShadow(),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: GestureDetector(
                  onPanUpdate: (d) => setState(() {
                    _pos = Offset(
                      (left + d.delta.dx).clamp(12.0, maxLeft),
                      (top + d.delta.dy).clamp(12.0, maxTop),
                    );
                  }),
                  child: Container(
                    height: AppTokens.topBarHeight,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      border: Border(
                        bottom: BorderSide(
                          color: AppTokens.borderSubtle,
                          width: 0.75,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.pictureInPicture2,
                          size: AppTokens.iconSm,
                          color: AppTokens.accentPrimary,
                        ),
                        const SizedBox(width: AppTokens.space2),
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
                          message: l10n?.openInNewTab ?? 'Dock into tab',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                            hoverColor: AppTokens.hoverBg,
                            onTap: widget.onDockBack,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                LucideIcons.panelRightOpen,
                                size: AppTokens.iconSm,
                                color: AppTokens.inkSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTokens.space1),
                        Tooltip(
                          message: l10n?.close ?? 'Close',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                            hoverColor: AppTokens.hoverBg,
                            onTap: widget.onClose,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                LucideIcons.x,
                                size: AppTokens.iconSm,
                                color: AppTokens.inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space4,
                        AppTokens.space4,
                        AppTokens.space4,
                        AppTokens.space6,
                      ),
                      child: MarkdownBody(
                        data: widget.note.body.isEmpty
                            ? widget.note.rawContent
                            : widget.note.body,
                        selectable: true,
                        onTapLink: (text, href, title) {
                          if (href != null && href.isNotEmpty) {
                            widget.controller.navigateToWikilink(href);
                          }
                        },
                        styleSheet: MarkdownStyleSheet(
                          p: AppTheme.ui(
                            size: AppTokens.textBody,
                            color: AppTokens.inkPrimary,
                            height: AppTokens.editorLineHeight,
                          ),
                          h1: AppTheme.heading(size: 20),
                          h2: AppTheme.heading(size: 17),
                          h3: AppTheme.heading(size: 15),
                          a: AppTheme.ui(
                            size: AppTokens.textBody,
                            color: AppTokens.accentPrimary,
                          ),
                          code: AppTheme.mono(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkPrimary,
                          ).copyWith(backgroundColor: AppTokens.codeBg),
                          codeblockDecoration: BoxDecoration(
                            color: AppTokens.codeBg,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                            border: Border.all(color: AppTokens.borderSubtle),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeUpLeftDownRight,
                        child: GestureDetector(
                          onPanUpdate: (d) => setState(() {
                            _size = Size(
                              (width + d.delta.dx).clamp(260.0, maxW),
                              (height + d.delta.dy).clamp(180.0, maxH),
                            );
                          }),
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: Icon(
                              LucideIcons.moveDiagonal2,
                              size: AppTokens.iconXs,
                              color: AppTokens.inkMuted,
                            ),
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
