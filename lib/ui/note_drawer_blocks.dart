part of 'note_drawer.dart';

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
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        border: Border.all(color: AppTokens.border, width: 1),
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
                    onTap: () => widget.onOpen(hit.path),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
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
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(AppTokens.space3),
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              border: Border.all(color: AppTokens.border, width: 1),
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
          padding: const EdgeInsets.symmetric(vertical: 6),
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
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        border: Border.all(color: AppTokens.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: const BoxDecoration(
              color: AppTokens.surface,
              border: Border(
                bottom: BorderSide(color: AppTokens.border, width: 1),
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
                Tooltip(
                  message: copyLabel,
                  child: InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: code));
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        LucideIcons.files,
                        size: 12,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(AppTokens.space3),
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
            style: const TextStyle(
              color: AppTokens.inkMuted,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: raw,
            style: const TextStyle(color: AppTokens.statusOk),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: raw,
            style: const TextStyle(color: AppTokens.statusWarn),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: raw,
            style: const TextStyle(
              color: AppTokens.signalRec,
              fontWeight: FontWeight.w600,
            ),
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

class _ReadingCallout extends StatefulWidget {
  const _ReadingCallout({
    required this.type,
    required this.title,
    required this.child,
    this.foldMarker = '',
  });

  final String type;
  final String title;
  final Widget child;
  final String foldMarker;

  @override
  State<_ReadingCallout> createState() => _ReadingCalloutState();
}

class _ReadingCalloutState extends State<_ReadingCallout> {
  late bool _collapsed;

  @override
  void initState() {
    super.initState();
    _collapsed = widget.foldMarker == '-';
  }

  @override
  void didUpdateWidget(covariant _ReadingCallout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.foldMarker != widget.foldMarker) {
      _collapsed = widget.foldMarker == '-';
    }
  }

  IconData _icon() {
    switch (widget.type) {
      case 'warning':
      case 'caution':
      case 'attention':
      case 'danger':
      case 'error':
      case 'failure':
      case 'fail':
      case 'missing':
      case 'bug':
        return LucideIcons.triangleAlert;
      case 'success':
      case 'check':
      case 'done':
        return LucideIcons.shieldCheck;
      case 'tip':
      case 'hint':
      case 'important':
        return LucideIcons.sparkles;
      case 'question':
      case 'help':
      case 'faq':
        return LucideIcons.compass;
      case 'example':
      case 'quote':
      case 'cite':
      case 'abstract':
      case 'summary':
      case 'tldr':
        return LucideIcons.bookOpen;
      case 'todo':
        return LucideIcons.check;
      default:
        return LucideIcons.fileText;
    }
  }

  Color _accent() {
    switch (widget.type) {
      case 'warning':
      case 'caution':
      case 'attention':
      case 'danger':
      case 'error':
      case 'failure':
      case 'fail':
      case 'missing':
      case 'bug':
        return AppTokens.signalRec;
      case 'success':
      case 'check':
      case 'done':
        return AppTokens.statusOk;
      case 'tip':
      case 'hint':
      case 'important':
        return AppTokens.statusWarn;
      default:
        return AppTokens.inkSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final foldable = widget.foldMarker.isNotEmpty;
    final header = Row(
      children: [
        Icon(_icon(), size: 13, color: accent),
        const SizedBox(width: AppTokens.space2),
        Expanded(
          child: Text(
            widget.title,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              weight: FontWeight.w600,
              color: AppTokens.inkPrimary,
            ),
          ),
        ),
        if (foldable)
          Icon(
            _collapsed ? LucideIcons.chevronRight : LucideIcons.chevronDown,
            size: 13,
            color: AppTokens.inkMuted,
          ),
      ],
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space3,
        AppTokens.space2,
        AppTokens.space3,
        AppTokens.space2,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          left: BorderSide(color: accent, width: 2),
          top: const BorderSide(color: AppTokens.border, width: 1),
          right: const BorderSide(color: AppTokens.border, width: 1),
          bottom: const BorderSide(color: AppTokens.border, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (foldable)
            InkWell(
              onTap: () => setState(() => _collapsed = !_collapsed),
              child: header,
            )
          else
            header,
          if (!_collapsed) ...[
            const SizedBox(height: AppTokens.space1),
            widget.child,
          ],
        ],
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
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    _expanded
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: 13,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Text(
                    '${widget.l10n.panelBacklinks} (${uniqueSources.length})',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            for (final source in uniqueSources.values)
              InkWell(
                onTap: () =>
                    widget.controller.selectNode(source.id, openDrawer: true),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: AppTokens.space2,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.cornerDownRight,
                        size: 12,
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
      padding: EdgeInsets.only(left: indent * 6.0, top: 2, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: checkboxKey,
            onTap: onToggle,
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            child: Padding(
              padding: const EdgeInsets.only(top: 2, right: AppTokens.space2),
              child: Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: checked ? AppTokens.elevated : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                  border: Border.all(
                    color: checked
                        ? AppTokens.inkSecondary
                        : AppTokens.borderStrong,
                    width: 1,
                  ),
                ),
                child: checked
                    ? const Icon(
                        LucideIcons.check,
                        size: 10,
                        color: AppTokens.inkPrimary,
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

class _EditorToolChip extends StatelessWidget {
  const _EditorToolChip({
    required this.label,
    required this.onTap,
    this.isSignal = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isSignal;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.space1),
      child: Center(
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              border: Border.all(
                color: isSignal
                    ? AppTokens.signalRec.withValues(alpha: 0.6)
                    : AppTokens.border,
                width: 1,
              ),
            ),
            child: Text(
              label,
              style: AppTheme.mono(
                size: 10,
                color: isSignal ? AppTokens.signalRec : AppTokens.inkSecondary,
              ),
            ),
          ),
        ),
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
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTokens.border, width: 1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  directionIcon,
                  size: 13,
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
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      side: const BorderSide(
                        color: AppTokens.borderStrong,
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
                            height: 30,
                            child: Text(
                              localizedRelationLabel(l10n, type),
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkPrimary,
                              ),
                            ),
                          ),
                      if (onRetype != null && onRemove != null)
                        const PopupMenuDivider(height: 1),
                      if (onRemove != null)
                        PopupMenuItem<String>(
                          value: '__remove__',
                          height: 30,
                          child: Text(
                            l10n.removeLinkTooltip,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.signalRec,
                            ),
                          ),
                        ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        LucideIcons.ellipsisVertical,
                        size: 13,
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
                padding: const EdgeInsets.only(left: 21),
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
