import 'dart:async';

import 'package:flutter/material.dart';

import '../core/bridge/generated/api/note_api.dart' as note_bridge;
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Vault-wide full-text search overlay backed by the Rust FTS5 index.
class GlobalSearchOverlay extends StatefulWidget {
  const GlobalSearchOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  State<GlobalSearchOverlay> createState() => _GlobalSearchOverlayState();
}

class _GlobalSearchOverlayState extends State<GlobalSearchOverlay> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _debounce;
  note_bridge.SearchResults? _results;
  bool _loading = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.controller.takePendingSearchQuery();
    if (initial != null && initial.trim().isNotEmpty) {
      _queryController.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(initial);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () => _run(value));
  }

  Future<void> _run(String rawQuery) async {
    final query = rawQuery.trim();
    final generation = ++_generation;
    if (query.isEmpty) {
      if (!mounted) return;
      setState(() {
        _results = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await widget.controller.searchNotes(query, limit: 50);
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (err) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = err.toString();
        _results = null;
        _loading = false;
      });
    }
  }

  List<String> _highlightTerms(String query) {
    final terms = <String>[];
    for (final raw in query.split(RegExp(r'\s+'))) {
      var term = raw.trim();
      if (term.isEmpty) continue;
      if (term.startsWith('-')) term = term.substring(1);
      if (term.contains(':') ||
          term.startsWith('/') ||
          term.startsWith('(') ||
          term.startsWith('"')) {
        continue;
      }
      if (term.length >= 2) terms.add(term);
    }
    return terms;
  }

  List<TextSpan> _highlight(String text, String query, TextStyle base) {
    final terms = _highlightTerms(query);
    if (terms.isEmpty) return <TextSpan>[TextSpan(text: text, style: base)];
    final pattern = RegExp(
      terms.map(RegExp.escape).join('|'),
      caseSensitive: false,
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
            fontWeight: FontWeight.w700,
            backgroundColor: AppTokens.signalRec.withValues(alpha: 0.18),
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

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      hintStyle: AppTheme.ui(
        size: AppTokens.textBody,
        color: AppTokens.inkMuted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final query = _queryController.text;
    final history = widget.controller.searchHistory;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(280.0, 640.0),
        constraints: const BoxConstraints(maxHeight: 560),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderStrong, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space3,
                AppTokens.space2,
                AppTokens.space3,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.globalSearchTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: 18,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(Icons.close, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Padding(
              padding: const EdgeInsets.all(AppTokens.space3),
              child: Row(
                children: [
                  Icon(Icons.search, size: 16, color: AppTokens.inkMuted),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: TextField(
                      controller: _queryController,
                      autofocus: true,
                      onChanged: _onChanged,
                      onSubmitted: _run,
                      style: AppTheme.ui(size: AppTokens.textBody),
                      decoration: _inputDecoration(l10n.globalSearchHint),
                    ),
                  ),
                  if (_loading)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space3,
                0,
                AppTokens.space3,
                AppTokens.space2,
              ),
              child: Text(
                l10n.searchOperatorsHint,
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Flexible(child: _buildBody(l10n, query, history)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n, String query, List<String> history) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Text(
          _error!,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.signalRec,
          ),
        ),
      );
    }
    if (query.trim().isEmpty) {
      if (history.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Text(
            l10n.searchNoResults,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.searchHistory,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.controller.clearSearchHistory(),
                  child: Text(
                    l10n.searchClearHistory,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space2,
              children: [
                for (final item in history)
                  InkWell(
                    onTap: () {
                      _queryController.text = item;
                      _queryController.selection = TextSelection.collapsed(
                        offset: item.length,
                      );
                      _run(item);
                      setState(() {});
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: AppTokens.space1,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppTokens.border),
                        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      ),
                      child: Text(
                        item,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final results = _results;
    if (results == null) {
      if (_loading) {
        return Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Text(
            l10n.searchingLabel,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Text(
          l10n.searchNoResults,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    if (results.hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Text(
          l10n.searchNoResults,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space3,
            AppTokens.space2,
            AppTokens.space3,
            AppTokens.space1,
          ),
          child: Text(
            l10n.searchResultCount(results.total),
            style: AppTheme.mono(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: results.hits.length,
            itemBuilder: (context, index) {
              final hit = results.hits[index];
              return InkWell(
                onTap: () {
                  widget.controller.addSearchHistory(query);
                  widget.onClose();
                  widget.controller.openNoteByPath(hit.path);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space3,
                    vertical: AppTokens.space2,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppTokens.border, width: 1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              hit.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: AppTokens.textBody,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${hit.line}',
                            style: AppTheme.mono(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hit.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                      const SizedBox(height: AppTokens.space1),
                      RichText(
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          children: _highlight(
                            hit.lineText.trim(),
                            query,
                            AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
