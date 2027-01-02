part of 'workspace_sidebars.dart';

enum _SearchSort { relevance, fileName, modifiedNew, modifiedOld }

class WorkspaceSearchSidebar extends StatefulWidget {
  const WorkspaceSearchSidebar({
    required this.controller,
    required this.l10n,
    super.key,
  });

  final WorkspaceController controller;
  final AppLocalizations l10n;

  @override
  State<WorkspaceSearchSidebar> createState() => _WorkspaceSearchSidebarState();
}

class _WorkspaceSearchSidebarState extends State<WorkspaceSearchSidebar> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  int _requestId = 0;
  List<({String path, String title, String snippet, int line})> _results =
      const [];
  bool _searching = false;
  bool _matchCase = false;
  bool _regex = false;
  bool _collapse = false;
  final Set<String> _collapsedPaths = <String>{};
  bool _showExplain = false;
  _SearchSort _sort = _SearchSort.relevance;
  String _lastRunQuery = '';
  double _tookMs = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  String _effectiveQuery(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return query;
    if (_regex) {
      if (query.startsWith('/')) return query;
      return _matchCase ? '/$query/' : '/$query/i';
    }
    if (_matchCase &&
        !RegExp(
          r'(?:^|\s)(?:match-case|ignore-case):',
          caseSensitive: false,
        ).hasMatch(query)) {
      if (!query.contains(' ') && !query.contains(':')) {
        return 'match-case:$query';
      }
      if (!query.contains(':')) {
        final escaped = query.replaceAll('"', r'\"');
        return 'match-case:"$escaped"';
      }
      final parts = query.split(RegExp(r'\s+'));
      return parts
          .map((part) {
            if (part.isEmpty ||
                part.contains(':') ||
                part.startsWith('[') ||
                part.startsWith('-') ||
                part.startsWith('/') ||
                part.toUpperCase() == 'OR') {
              return part;
            }
            return 'match-case:$part';
          })
          .join(' ');
    }
    return query;
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _run(value));
    setState(() {});
  }

  Future<void> _run(String raw) async {
    final query = raw.trim();
    final requestId = ++_requestId;
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _results = const [];
          _searching = false;
        });
      }
      return;
    }
    setState(() {
      _searching = true;
      _lastRunQuery = _effectiveQuery(query);
    });
    try {
      final response = await widget.controller.searchNotes(
        _effectiveQuery(query),
        limit: 200,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searching = false;
        _tookMs = response.tookMs;
        _results = response.hits
            .map(
              (hit) => (
                path: hit.path,
                title: hit.path,
                snippet: hit.lineText.trim(),
                line: hit.line,
              ),
            )
            .toList(growable: false);
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searching = false;
        _results = const [];
      });
    }
  }

  List<({String path, String title, String snippet, int line})>
  _sortedResults() {
    final results =
        List<({String path, String title, String snippet, int line})>.of(
          _results,
        );
    if (_sort == _SearchSort.relevance) return results;
    final modifiedByPath =
        (_sort == _SearchSort.modifiedNew || _sort == _SearchSort.modifiedOld)
        ? <String, DateTime>{
            for (final note in widget.controller.snapshot.notes)
              note.relativePath: note.modifiedAt,
          }
        : const <String, DateTime>{};
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    results.sort((a, b) {
      switch (_sort) {
        case _SearchSort.relevance:
          return 0;
        case _SearchSort.fileName:
          return p
              .basename(a.path.toLowerCase())
              .compareTo(p.basename(b.path.toLowerCase()));
        case _SearchSort.modifiedNew:
        case _SearchSort.modifiedOld:
          final result = (modifiedByPath[b.path] ?? epoch).compareTo(
            modifiedByPath[a.path] ?? epoch,
          );
          return _sort == _SearchSort.modifiedNew ? result : -result;
      }
    });
    return results;
  }

  Map<String, List<({String path, String title, String snippet, int line})>>
  _groupedResults() {
    final grouped =
        <
          String,
          List<({String path, String title, String snippet, int line})>
        >{};
    for (final result in _sortedResults()) {
      grouped.putIfAbsent(result.path, () => []).add(result);
    }
    return grouped;
  }

  List<({String token, String kind})> _explainTokens(AppLocalizations l10n) {
    final raw = _lastRunQuery.trim();
    if (raw.isEmpty) return const [];
    final tokens = <String>[];
    final buffer = StringBuffer();
    var inQuote = false;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == '"') {
        inQuote = !inQuote;
        buffer.write(ch);
        continue;
      }
      if (!inQuote && (ch == ' ' || ch == '(' || ch == ')')) {
        final token = buffer.toString().trim();
        if (token.isNotEmpty) tokens.add(token);
        buffer.clear();
        continue;
      }
      buffer.write(ch);
    }
    final tail = buffer.toString().trim();
    if (tail.isNotEmpty) tokens.add(tail);
    final explained = <({String token, String kind})>[];
    for (final token in tokens) {
      String kind = l10n.searchExplainTerm;
      if (token.toUpperCase() == 'OR') {
        kind = l10n.searchExplainOr;
      } else if (token.startsWith('-') && token.length > 1) {
        kind = l10n.searchExplainNegation;
      } else if (token.startsWith('/') || _regex) {
        kind = l10n.searchExplainRegex;
      } else if (token.startsWith('"')) {
        kind = l10n.searchExplainPhrase;
      } else if (token.startsWith('[')) {
        kind = l10n.searchExplainProperty;
      } else if (RegExp(
        r'^task(-todo|-done)?:',
        caseSensitive: false,
      ).hasMatch(token)) {
        kind = l10n.searchExplainTask;
      } else if (RegExp(
        r'^(path|file|tag|content|line|section|block|match-case|ignore-case):',
        caseSensitive: false,
      ).hasMatch(token)) {
        kind = l10n.searchExplainFilter;
      }
      explained.add((token: token, kind: kind));
    }
    return explained;
  }

  List<TextSpan> _highlightSnippet(String text, String query, TextStyle base) {
    final terms = GlobalSearchOverlay.highlightTerms(query);
    if (terms.isEmpty) return <TextSpan>[TextSpan(text: text, style: base)];
    final pattern = RegExp(
      terms.map(RegExp.escape).join('|'),
      caseSensitive: _matchCase,
      unicode: true,
    );
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, match.start), style: base),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: base.copyWith(
            color: AppTokens.inkPrimary,
            fontWeight: FontWeight.w600,
            backgroundColor: AppTokens.highlightBg,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: base));
    }
    return spans;
  }

  Future<void> _copyResults() async {
    final l10n = widget.l10n;
    final text = _sortedResults()
        .map((result) => '${result.path}: ${result.snippet}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          l10n.copyPathDone,
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
      ),
    );
  }

  void _useQuery(String query) {
    _query.text = query;
    _query.selection = TextSelection.collapsed(offset: query.length);
    _debounce?.cancel();
    _run(query);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final queryText = _query.text.trim();
    final grouped = _groupedResults();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppTokens.space2),
          child: Column(
            children: [
              TextField(
                controller: _query,
                onChanged: _onChanged,
                onSubmitted: (value) {
                  widget.controller.addSearchHistory(value);
                  _run(value);
                },
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.searchSidebarHint,
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: AppTokens.iconXs,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.space1 + 2),
              Row(
                children: [
                  _SearchToggle(
                    label: 'Aa',
                    tooltip: l10n.searchMatchCase,
                    active: _matchCase,
                    onTap: () {
                      setState(() => _matchCase = !_matchCase);
                      _run(_query.text);
                    },
                  ),
                  _SearchToggle(
                    label: '.*',
                    tooltip: l10n.searchRegex,
                    active: _regex,
                    onTap: () {
                      setState(() => _regex = !_regex);
                      _run(_query.text);
                    },
                  ),
                  _SearchToggle(
                    icon: _collapse
                        ? LucideIcons.chevronsUpDown
                        : LucideIcons.chevronsDownUp,
                    tooltip: l10n.searchCollapse,
                    active: _collapse,
                    onTap: () => setState(() {
                      _collapse = !_collapse;
                      _collapsedPaths.clear();
                      if (_collapse) {
                        _collapsedPaths.addAll(grouped.keys);
                      }
                    }),
                  ),
                  _SearchToggle(
                    icon: LucideIcons.compass,
                    tooltip: l10n.searchExplain,
                    active: _showExplain,
                    onTap: () => setState(() => _showExplain = !_showExplain),
                  ),
                  const Spacer(),
                  PopupMenuButton<_SearchSort>(
                    tooltip: l10n.explorerSortTooltip,
                    padding: EdgeInsets.zero,
                    iconSize: AppTokens.iconSm,
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(28, 28),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                      hoverColor: AppTokens.hoverBg,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    icon: Icon(
                      LucideIcons.slidersHorizontal,
                      color: AppTokens.inkMuted,
                    ),
                    onSelected: (value) => setState(() => _sort = value),
                    itemBuilder: (context) => [
                      for (final option in _SearchSort.values)
                        CheckedPopupMenuItem<_SearchSort>(
                          value: option,
                          checked: _sort == option,
                          child: Text(switch (option) {
                            _SearchSort.relevance => l10n.searchSortRelevance,
                            _SearchSort.fileName => l10n.searchSortFileName,
                            _SearchSort.modifiedNew =>
                              l10n.searchSortModifiedNew,
                            _SearchSort.modifiedOld =>
                              l10n.searchSortModifiedOld,
                          }, style: AppTheme.ui(size: AppTokens.textMeta)),
                        ),
                    ],
                  ),
                  Tooltip(
                    message: l10n.searchSave,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: queryText.isEmpty
                          ? null
                          : () => widget.controller.saveSearch(queryText),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          LucideIcons.bookmark,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: l10n.searchCopy,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: _results.isEmpty ? null : _copyResults,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          LucideIcons.files,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_showExplain && _lastRunQuery.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppTokens.space3),
                  decoration: BoxDecoration(
                    color: AppTokens.canvas,
                    border: Border.all(color: AppTokens.borderSubtle, width: 1),
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.searchExplainTitle,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w600,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: AppTokens.space1),
                      for (final entry in _explainTokens(l10n))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• ${entry.token} — ${entry.kind}',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: AppTokens.borderSubtle),
        Expanded(
          child: queryText.isEmpty
              ? _buildHistory(l10n)
              : _searching && _results.isEmpty
              ? const Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                )
              : _results.isEmpty
              ? _SidebarMessage(text: l10n.searchNoResults)
              : ListView(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppTokens.space1,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space3,
                        vertical: AppTokens.space1 + 2,
                      ),
                      child: Text(
                        l10n.searchResultsCount(
                          _results.length,
                          _tookMs.toStringAsFixed(1),
                        ),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                          tabular: true,
                        ),
                      ),
                    ),
                    for (final entry in grouped.entries) ...[
                      _SearchFileHeader(
                        path: entry.key,
                        count: entry.value.length,
                        collapsed: _collapsedPaths.contains(entry.key),
                        onTap: () {
                          setState(() {
                            if (!_collapsedPaths.remove(entry.key)) {
                              _collapsedPaths.add(entry.key);
                            }
                            _collapse =
                                grouped.isNotEmpty &&
                                _collapsedPaths.length == grouped.length;
                          });
                        },
                        onOpen: () => widget.controller.openNoteByPath(
                          entry.key,
                          openDrawer: true,
                        ),
                      ),
                      if (!_collapsedPaths.contains(entry.key))
                        for (final hit in entry.value)
                          NoteHoverPreview(
                            controller: widget.controller,
                            notePath: hit.path,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.space2,
                                vertical: 1,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusSm,
                                ),
                                hoverColor: AppTokens.hoverBg,
                                onTap: () {
                                  widget.controller.addSearchHistory(queryText);
                                  widget.controller.openNoteByPath(
                                    hit.path,
                                    openDrawer: true,
                                    line: hit.line,
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppTokens.space2 + 2,
                                    vertical: 7,
                                  ),
                                  child: RichText(
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    text: TextSpan(
                                      children: _highlightSnippet(
                                        hit.snippet.isEmpty
                                            ? entry.key
                                            : hit.snippet,
                                        queryText,
                                        AppTheme.ui(
                                          size: AppTokens.textMeta,
                                          color: AppTokens.inkSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildHistory(AppLocalizations l10n) {
    final saved = widget.controller.savedSearches;
    final history = widget.controller.searchHistory;
    if (saved.isEmpty && history.isEmpty) {
      return _SidebarMessage(text: l10n.searchEmptyHint);
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
      children: [
        if (saved.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1,
            ),
            child: Text(
              l10n.searchSaved,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
          for (final query in saved)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 1,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () => _useQuery(query),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2 + 2,
                          vertical: 7,
                        ),
                        child: Text(
                          query,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => widget.controller.removeSavedSearch(query),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        LucideIcons.x,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppTokens.space3),
        ],
        if (history.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.searchHistory,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  onTap: widget.controller.clearSearchHistory,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space1 + 2,
                      vertical: 2,
                    ),
                    child: Text(
                      l10n.clearHistory,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final query in history)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 1,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                hoverColor: AppTokens.hoverBg,
                onTap: () => _useQuery(query),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2 + 2,
                    vertical: 7,
                  ),
                  child: Text(
                    query,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SearchToggle extends StatelessWidget {
  const _SearchToggle({
    this.label,
    this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final String? label;
  final IconData? icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(right: AppTokens.space1),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: active ? AppTokens.activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: icon != null
                ? Icon(
                    icon,
                    size: AppTokens.iconXs,
                    color: active
                        ? AppTokens.accentPrimary
                        : AppTokens.inkMuted,
                  )
                : Text(
                    label ?? '',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: active
                          ? AppTokens.accentPrimary
                          : AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SearchFileHeader extends StatelessWidget {
  const _SearchFileHeader({
    required this.path,
    required this.count,
    required this.collapsed,
    required this.onTap,
    required this.onOpen,
  });

  final String path;
  final int count;
  final bool collapsed;
  final VoidCallback onTap;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space2,
        AppTokens.space2,
        AppTokens.space2,
        1,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2 + 2,
            vertical: 6,
          ),
          child: Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                hoverColor: AppTokens.hoverBg,
                onTap: onTap,
                child: Icon(
                  collapsed
                      ? LucideIcons.chevronRight
                      : LucideIcons.chevronDown,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(width: AppTokens.space1 + 2),
              Expanded(
                child: Text(
                  p.basenameWithoutExtension(path),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Text(
                '$count',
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
    );
  }
}
