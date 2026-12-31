part of 'note_drawer.dart';

class _SelectionMenuItem {
  const _SelectionMenuItem({
    required this.label,
    this.icon,
    this.onSelected,
    this.children = const <_SelectionMenuItem>[],
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onSelected;
  final List<_SelectionMenuItem> children;

  bool get hasSubmenu => children.isNotEmpty;
}

/// Obsidian-style vertical right-click menu positioned at the selection anchor,
/// with hover/tap submenus for Heading / Format / Insert actions.
class _SelectionMenuOverlay extends StatefulWidget {
  const _SelectionMenuOverlay({
    required this.anchor,
    required this.entries,
    required this.onDismiss,
  });

  final Offset anchor;
  final List<_SelectionMenuItem> entries;
  final VoidCallback onDismiss;

  @override
  State<_SelectionMenuOverlay> createState() => _SelectionMenuOverlayState();
}

class _SelectionMenuOverlayState extends State<_SelectionMenuOverlay> {
  static const double _menuWidth = 226;
  static const double _itemHeight = 32;
  int? _openSubmenu;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final maxHeight = constraints.maxHeight;
        final estimatedHeight = math.min(
          widget.entries.length * _itemHeight + 12,
          maxHeight - 16,
        );
        final left = widget.anchor.dx
            .clamp(8.0, math.max(8.0, maxWidth - _menuWidth - 8))
            .toDouble();
        final top = widget.anchor.dy
            .clamp(8.0, math.max(8.0, maxHeight - estimatedHeight - 8))
            .toDouble();
        Widget buildColumn(List<_SelectionMenuItem> items) {
          return Material(
            color: AppTokens.overlay,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              side: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.max(120, maxHeight - 24),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      _buildItem(items[i], i, items.length),
                  ],
                ),
              ),
            ),
          );
        }

        final openIndex = _openSubmenu;
        final openItem = openIndex != null &&
                openIndex >= 0 &&
                openIndex < widget.entries.length &&
                widget.entries[openIndex].hasSubmenu
            ? widget.entries[openIndex]
            : null;
        double? submenuLeft;
        double? submenuTop;
        if (openItem != null) {
          var candidateLeft = left + _menuWidth + 4;
          if (candidateLeft + _menuWidth > maxWidth - 8) {
            candidateLeft = math.max(8.0, left - _menuWidth - 4);
          }
          submenuLeft = candidateLeft;
          final subHeight = openItem.children.length * _itemHeight + 12;
          submenuTop = (top + (openIndex! * _itemHeight) + 6)
              .clamp(8.0, math.max(8.0, maxHeight - subHeight - 8))
              .toDouble();
        }
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                onSecondaryTap: widget.onDismiss,
              ),
            ),
            Positioned(
              left: left,
              top: top,
              child: SizedBox(
                width: _menuWidth,
                child: buildColumn(widget.entries),
              ),
            ),
            if (openItem != null && submenuLeft != null && submenuTop != null)
              Positioned(
                left: submenuLeft,
                top: submenuTop,
                child: SizedBox(
                  width: _menuWidth,
                  child: buildColumn(openItem.children),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildItem(_SelectionMenuItem item, int index, int total) {
    final selected = _openSubmenu == index && item.hasSubmenu;
    return MouseRegion(
      onEnter: (_) {
        if (item.hasSubmenu) {
          if (_openSubmenu != index) setState(() => _openSubmenu = index);
        } else if (_openSubmenu != null) {
          setState(() => _openSubmenu = null);
        }
      },
      child: InkWell(
        onTap: () {
          if (item.hasSubmenu) {
            setState(() => _openSubmenu = _openSubmenu == index ? null : index);
          } else {
            widget.onDismiss();
            item.onSelected?.call();
          }
        },
        hoverColor: AppTokens.hoverBg,
        child: Container(
          height: _itemHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
          color: selected
              ? AppTokens.activeBg
              : Colors.transparent,
          child: Row(
            children: [
              if (item.icon != null) ...[
                Icon(
                  item.icon!,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkSecondary,
                ),
                const SizedBox(width: AppTokens.space2),
              ],
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkPrimary,
                  ),
                ),
              ),
              if (item.hasSubmenu)
                Icon(
                  LucideIcons.chevronRight,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReadingQueryEmbed extends StatefulWidget {
  const _ReadingQueryEmbed({
    required this.controller,
    required this.query,
    required this.l10n,
    required this.onOpen,
  });

  final WorkspaceController controller;
  final String query;
  final AppLocalizations l10n;
  final ValueChanged<String> onOpen;

  @override
  State<_ReadingQueryEmbed> createState() => _ReadingQueryEmbedState();
}

class _ReadingQueryEmbedState extends State<_ReadingQueryEmbed> {
  Future<dynamic>? _future;
  String? _loadedQuery;
  DateTime? _loadedScannedAt;

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  @override
  void didUpdateWidget(covariant _ReadingQueryEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureLoaded();
  }

  void _ensureLoaded() {
    if (widget.query.isEmpty) {
      _future = null;
      _loadedQuery = null;
      return;
    }
    final scannedAt = widget.controller.snapshot.scannedAt;
    if (_loadedQuery != widget.query || _loadedScannedAt != scannedAt) {
      _loadedQuery = widget.query;
      _loadedScannedAt = scannedAt;
      _future = widget.controller.searchNotes(widget.query, limit: 8);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.query.isEmpty || _future == null) return const SizedBox.shrink();
    final l10n = widget.l10n;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
      ),
      child: FutureBuilder(
        future: _future,
        builder: (context, snapshot) {
          final results = snapshot.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'query: ${widget.query}',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              if (snapshot.connectionState != ConnectionState.done)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                )
              else if (results == null || results.hits.isEmpty)
                Text(
                  l10n.searchNoResults,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                )
              else
                for (final hit in results.hits.take(8))
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => widget.onOpen(hit.path),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: 5,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.basenameWithoutExtension(hit.path),
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            hit.lineText.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _ReadingPluginCodeBlock extends StatefulWidget {
  const _ReadingPluginCodeBlock({
    required this.controller,
    required this.language,
    required this.code,
    required this.notePath,
    required this.copyLabel,
  });

  final WorkspaceController controller;
  final String language;
  final String code;
  final String notePath;
  final String copyLabel;

  @override
  State<_ReadingPluginCodeBlock> createState() =>
      _ReadingPluginCodeBlockState();
}

class _ReadingPluginCodeBlockState extends State<_ReadingPluginCodeBlock> {
  Future<plugin_bridge.PluginCodeBlockResult?>? _future;
  String? _cacheKey;

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  @override
  void didUpdateWidget(covariant _ReadingPluginCodeBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureLoaded();
  }

  void _ensureLoaded() {
    final key =
        '${widget.language}|${widget.notePath}|${widget.code.hashCode}|${widget.controller.snapshot.scannedAt.millisecondsSinceEpoch}';
    if (_cacheKey != key) {
      _cacheKey = key;
      _future = widget.controller.pluginRenderCodeBlock(
        widget.language,
        widget.code,
        context: <String, dynamic>{
          'notePath': widget.notePath,
          'language': widget.language,
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<plugin_bridge.PluginCodeBlockResult?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
            padding: const EdgeInsets.all(AppTokens.space3),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
            ),
            child: const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          );
        }
        final rendered = snapshot.data;
        if (rendered == null || rendered.schemaJson.trim().isEmpty) {
          return _ReadingCodeBlock(
            code: widget.code,
            language: widget.language,
            copyLabel: widget.copyLabel,
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space3),
          child: PluginViewPanel(
            pluginId: rendered.pluginId,
            viewId: 'codeblock:${widget.language}',
            schemaJson: rendered.schemaJson,
            onEvent: (event) async {
              await widget.controller.pluginUiEvent(
                rendered.pluginId,
                'codeblock:${widget.language}',
                jsonEncode(event),
              );
            },
          ),
        );
      },
    );
  }
}

class _ReadingCodeBlock extends StatelessWidget {
  const _ReadingCodeBlock({
    required this.code,
    required this.language,
    required this.copyLabel,
  });

  final String code;
  final String language;
  final String copyLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.codeBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1 + 2,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              border: Border(
                bottom: BorderSide(color: AppTokens.borderSubtle, width: 1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    language.isEmpty ? 'code' : language,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                _CopyCodeButton(code: code, copyLabel: copyLabel),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(AppTokens.space4),
            child: SelectableText.rich(
              TextSpan(
                style: AppTheme.mono(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkPrimary,
                ).copyWith(height: 1.55),
                children: _highlightCodeSpans(code, language),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static final RegExp _codeTokenPattern = RegExp(
    r'(//[^\n]*|/\*[\s\S]*?\*/|#[^\n]*|--[^\n]*)|'
    r'''("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|'''
    r'\b(0x[0-9a-fA-F]+|\d+(?:\.\d+)?)\b|'
    r'\b(void|final|const|var|let|mut|pub|fn|func|function|def|class|struct|enum|impl|trait|interface|type|return|if|else|switch|case|match|for|while|break|continue|import|export|from|as|async|await|try|catch|throw|new|this|self|super|true|false|null|None|Some|Ok|Err|SELECT|FROM|WHERE|JOIN|ORDER|GROUP|BY|INSERT|UPDATE|DELETE|CREATE|TABLE)\b',
  );

  static List<TextSpan> _highlightCodeSpans(String code, String language) {
    if (code.isEmpty) return const <TextSpan>[TextSpan(text: '')];
    final lowerLang = language.trim().toLowerCase();
    final allowHashComment = const <String>{
      'py',
      'python',
      'sh',
      'bash',
      'zsh',
      'yaml',
      'yml',
      'toml',
      'rb',
      'ruby',
    }.contains(lowerLang);
    final allowDashComment = lowerLang == 'sql';

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in _codeTokenPattern.allMatches(code)) {
      final raw = match.group(0)!;
      final comment = match.group(1);
      if (comment != null) {
        if (comment.startsWith('#') && !allowHashComment) continue;
        if (comment.startsWith('--') && !allowDashComment) continue;
      }
      if (match.start < cursor) continue;
      if (match.start > cursor) {
        spans.add(TextSpan(text: code.substring(cursor, match.start)));
      }
      if (comment != null) {
        spans.add(
          TextSpan(
            text: raw,
            style: AppTheme.mono(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ).copyWith(fontStyle: FontStyle.italic, height: 1.55),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: raw,
            style: AppTheme.mono(
              size: AppTokens.textMeta,
              color: AppTokens.statusOk,
            ).copyWith(height: 1.55),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: raw,
            style: AppTheme.mono(
              size: AppTokens.textMeta,
              color: AppTokens.statusWarn,
            ).copyWith(height: 1.55),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: raw,
            style: AppTheme.mono(
              size: AppTokens.textMeta,
              weight: FontWeight.w600,
              color: AppTokens.accentPrimary,
            ).copyWith(height: 1.55),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < code.length) {
      spans.add(TextSpan(text: code.substring(cursor)));
    }
    return spans;
  }
}

class _ReadingCallout extends StatelessWidget {
  const _ReadingCallout({
    required this.type,
    required this.title,
    required this.child,
    required this.foldable,
    required this.collapsed,
    required this.onToggle,
  });

  final String type;
  final String title;
  final Widget child;
  final bool foldable;
  final bool collapsed;
  final VoidCallback onToggle;

  /// Consistent semantic icon per callout kind; all callouts share the single
  /// Calm Paper accent instead of traffic-light colors.
  IconData _icon() {
    switch (type) {
      case 'warning':
      case 'caution':
      case 'attention':
        return LucideIcons.triangleAlert;
      case 'danger':
      case 'error':
      case 'failure':
      case 'fail':
      case 'missing':
      case 'bug':
        return LucideIcons.octagonAlert;
      case 'success':
      case 'check':
      case 'done':
      case 'todo':
        return LucideIcons.shieldCheck;
      case 'tip':
      case 'hint':
      case 'important':
        return LucideIcons.lightbulb;
      case 'question':
      case 'help':
      case 'faq':
        return LucideIcons.compass;
      case 'quote':
      case 'cite':
        return LucideIcons.quote;
      case 'example':
      case 'abstract':
      case 'summary':
      case 'tldr':
        return LucideIcons.bookOpen;
      case 'info':
      case 'note':
        return LucideIcons.info;
      default:
        return LucideIcons.fileText;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTokens.accentPrimary;
    final header = Row(
      children: [
        Icon(_icon(), size: AppTokens.iconXs, color: accent),
        const SizedBox(width: AppTokens.space2),
        Expanded(
          child: Text(
            title,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              weight: FontWeight.w600,
              color: AppTokens.inkPrimary,
            ),
          ),
        ),
        if (foldable)
          Icon(
            collapsed ? LucideIcons.chevronRight : LucideIcons.chevronDown,
            size: AppTokens.iconXs,
            color: AppTokens.inkMuted,
          ),
      ],
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space4,
        vertical: AppTokens.space3,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.22), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (foldable)
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: header,
              ),
            )
          else
            header,
          if (!collapsed) ...[
            const SizedBox(height: AppTokens.space2),
            child,
          ],
        ],
      ),
    );
  }
}

class _CopyCodeButton extends StatefulWidget {
  const _CopyCodeButton({required this.code, required this.copyLabel});

  final String code;
  final String copyLabel;

  @override
  State<_CopyCodeButton> createState() => _CopyCodeButtonState();
}

class _CopyCodeButtonState extends State<_CopyCodeButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    _timer?.cancel();
    setState(() => _copied = true);
    _timer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.copyLabel,
      child: InkWell(
        onTap: _copy,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space1),
          child: Icon(
            _copied ? LucideIcons.check : LucideIcons.copy,
            size: AppTokens.iconXs,
            color: _copied ? AppTokens.statusOk : AppTokens.inkMuted,
          ),
        ),
      ),
    );
  }
}

class _InlineBacklinksSection extends StatefulWidget {
  const _InlineBacklinksSection({
    required this.node,
    required this.controller,
    required this.l10n,
  });

  final GraphNode node;
  final WorkspaceController controller;
  final AppLocalizations l10n;

  @override
  State<_InlineBacklinksSection> createState() =>
      _InlineBacklinksSectionState();
}

class _InlineBacklinksSectionState extends State<_InlineBacklinksSection> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    if (widget.controller.occlusionMode != OcclusionMode.off) {
      return const SizedBox.shrink();
    }
    final incoming = widget.controller.graph.incoming[widget.node.id] ?? const [];
    if (incoming.isEmpty) return const SizedBox.shrink();
    final uniqueSources = <String, GraphNode>{};
    for (final edge in incoming) {
      final src = widget.controller.graph.nodes[edge.sourceId];
      if (src != null) uniqueSources[src.id] = src;
    }
    if (uniqueSources.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: AppTokens.space4),
      padding: const EdgeInsets.only(top: AppTokens.space3),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppTokens.borderSubtle, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space1,
                vertical: 5,
              ),
              child: Row(
                children: [
                  Icon(
                    _expanded
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space1 + 2),
                  Text(
                    '${widget.l10n.panelBacklinks} (${uniqueSources.length})',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            for (final source in uniqueSources.values)
              InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                hoverColor: AppTokens.hoverBg,
                onTap: () =>
                    widget.controller.selectNode(source.id, openDrawer: true),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 5,
                    horizontal: AppTokens.space2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.cornerDownRight,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: Text(
                          source.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ReadingTaskRow extends StatelessWidget {
  const _ReadingTaskRow({
    required this.checkboxKey,
    required this.checked,
    required this.indent,
    required this.text,
    required this.child,
    required this.onToggle,
  });

  final Key checkboxKey;
  final bool checked;
  final int indent;
  final String text;
  final Widget child;
  final Future<void> Function() onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: indent * 6.0, top: 3, bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: checkboxKey,
            onTap: onToggle,
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            hoverColor: AppTokens.hoverBg,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, right: AppTokens.space2),
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: checked ? AppTokens.accentPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                  border: Border.all(
                    color: checked
                        ? AppTokens.accentPrimary
                        : AppTokens.borderStrong,
                    width: 1.25,
                  ),
                ),
                child: checked
                    ? Icon(
                        LucideIcons.check,
                        size: AppTokens.iconXs,
                        color: AppTokens.accentOnPrimary,
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: Opacity(opacity: checked ? 0.65 : 1, child: child),
          ),
        ],
      ),
    );
  }
}

class _RelationRow extends StatelessWidget {
  const _RelationRow({
    required this.directionIcon,
    required this.relationLabel,
    required this.targetLabel,
    required this.isSignal,
    required this.onTap,
    this.qualificationNote,
    this.onRetype,
    this.onRemove,
  });

  final IconData directionIcon;
  final String relationLabel;
  final String targetLabel;
  final String? qualificationNote;
  final bool isSignal;
  final VoidCallback onTap;
  final ValueChanged<String>? onRetype;
  final VoidCallback? onRemove;

  static const List<String> _retypeChoices = <String>[
    'parent',
    'child',
    'basis',
    'cause',
    'exception',
    'contrast',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      onTap: onTap,
      hoverColor: AppTokens.hoverBg,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2 + 1,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  directionIcon,
                  size: AppTokens.iconXs,
                  color: isSignal ? AppTokens.signalRec : AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Text(
                  relationLabel,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: isSignal
                        ? AppTokens.signalRec
                        : AppTokens.inkSecondary,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    targetLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w500,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                ),
                if (onRemove != null || onRetype != null) ...[
                  const SizedBox(width: AppTokens.space1),
                  PopupMenuButton<String>(
                    tooltip: l10n.changeLinkTypeTooltip,
                    color: AppTokens.overlay,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      side: BorderSide(
                        color: AppTokens.borderSubtle,
                        width: 1,
                      ),
                    ),
                    onSelected: (value) {
                      if (value == '__remove__') {
                        onRemove?.call();
                      } else {
                        onRetype?.call(value);
                      }
                    },
                    itemBuilder: (context) => <PopupMenuEntry<String>>[
                      if (onRetype != null)
                        for (final type in _retypeChoices)
                          PopupMenuItem<String>(
                            value: type,
                            height: 36,
                            child: Text(
                              localizedRelationLabel(l10n, type),
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                color: AppTokens.inkPrimary,
                              ),
                            ),
                          ),
                      if (onRetype != null && onRemove != null)
                        const PopupMenuDivider(height: 1),
                      if (onRemove != null)
                        PopupMenuItem<String>(
                          value: '__remove__',
                          height: 36,
                          child: Text(
                            l10n.removeLinkTooltip,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.signalRec,
                            ),
                          ),
                        ),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        LucideIcons.ellipsisVertical,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (qualificationNote != null &&
                qualificationNote!.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.only(left: 22),
                child: Text(
                  '— $qualificationNote',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
