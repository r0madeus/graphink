import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bridge/generated/api/note_api.dart' as note_bridge;
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

import 'responsive_utils.dart';

/// Vault-wide full-text search overlay backed by the Rust FTS5 index.
class GlobalSearchOverlay extends StatefulWidget {
  const GlobalSearchOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  /// Extracts positive search terms to highlight; skips negated (`-term`) and
  /// operator tokens so excluded words are never highlighted as matches.
  static List<String> highlightTerms(String query) {
    final terms = <String>[];
    for (final raw in query.split(RegExp(r'\s+'))) {
      final term = raw.trim();
      if (term.isEmpty) continue;
      if (term.startsWith('-')) continue;
      if (term.toUpperCase() == 'OR') continue;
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

  @override
  State<GlobalSearchOverlay> createState() => _GlobalSearchOverlayState();
}

class _GlobalSearchOverlayState extends State<GlobalSearchOverlay> {
  final TextEditingController _queryController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;
  note_bridge.SearchResults? _results;
  bool _loading = false;
  String? _error;
  int _generation = 0;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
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
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _debounce?.cancel();
    _scrollController.dispose();
    _queryController.dispose();
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final hits = _results?.hits;
    if (hits == null || hits.isEmpty) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % hits.length);
      _scrollToSelected();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected = (_selected - 1 + hits.length) % hits.length);
      _scrollToSelected();
      return true;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final hit = hits[_selected.clamp(0, hits.length - 1)];
      _openHit(hit);
      return true;
    }
    return false;
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients) return;
    const estRowHeight = 76.0;
    final viewport = _scrollController.position.viewportDimension;
    final currentOffset = _scrollController.offset;
    final itemTop = _selected * estRowHeight;
    final itemBottom = itemTop + estRowHeight;
    if (itemTop < currentOffset) {
      _scrollController.jumpTo(
        itemTop.clamp(0.0, _scrollController.position.maxScrollExtent),
      );
    } else if (itemBottom > currentOffset + viewport) {
      _scrollController.jumpTo(
        (itemBottom - viewport).clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        ),
      );
    }
  }

  void _openHit(note_bridge.SearchHit hit) {
    final query = _queryController.text.trim();
    if (query.isNotEmpty) {
      widget.controller.addSearchHistory(query);
    }
    widget.onClose();
    widget.controller.openNoteByPath(hit.path, line: hit.line);
  }

  void _onChanged(String value) {
    setState(() {});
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
        _selected = 0;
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
        _selected = 0;
        _loading = false;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (err) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = err.toString();
        _results = null;
        _selected = 0;
        _loading = false;
      });
    }
  }

  List<TextSpan> _highlight(String text, String query, TextStyle base) {
    final terms = GlobalSearchOverlay.highlightTerms(query);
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
    final touch = isTouchLayout(context);
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(280.0, 640.0),
        constraints: const BoxConstraints(maxHeight: 560),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: touch
                  ? AppTokens.mobileTopBarHeight
                  : AppTokens.modalHeaderHeight,
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space5,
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
                    LucideIcons.search,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Text(
                      l10n.globalSearchTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textSection,
                        weight: FontWeight.w600,
                        color: AppTokens.inkPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: touch ? AppTokens.iconMd : AppTokens.iconSm,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: touch ? kMinTouchTarget : 32,
                      minHeight: touch ? kMinTouchTarget : 32,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkSecondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                AppTokens.space3,
                AppTokens.space5,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.search,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space3),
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
                    )
                  else if (query.isNotEmpty)
                    InkWell(
                      onTap: () {
                        _queryController.clear();
                        _onChanged('');
                      },
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      child: Padding(
                        padding: const EdgeInsets.all(AppTokens.space1),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                0,
                AppTokens.space5,
                AppTokens.space3,
              ),
              child: Text(
                l10n.searchOperatorsHint,
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
            ),
            Divider(height: 1, color: AppTokens.borderSubtle),
            Flexible(child: _buildBody(l10n, query, history)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n, String query, List<String> history) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space5),
        child: Container(
          padding: const EdgeInsets.all(AppTokens.space3 + 2),
          decoration: BoxDecoration(
            color: AppTokens.signalRec.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(
              color: AppTokens.signalRec.withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            _error!,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.signalRec,
            ),
          ),
        ),
      );
    }
    if (query.trim().isEmpty) {
      if (history.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(AppTokens.space5),
          child: Text(
            l10n.searchEmptyHint,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.space5),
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
                      weight: FontWeight.w600,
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
                  Material(
                    color: AppTokens.elevated.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () {
                        _queryController.text = item;
                        _queryController.selection = TextSelection.collapsed(
                          offset: item.length,
                        );
                        _run(item);
                        setState(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space3,
                          vertical: AppTokens.space1 + 2,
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
          padding: const EdgeInsets.all(AppTokens.space5),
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
        padding: const EdgeInsets.all(AppTokens.space5),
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
        padding: const EdgeInsets.all(AppTokens.space5),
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
            AppTokens.space5,
            AppTokens.space3,
            AppTokens.space5,
            AppTokens.space2,
          ),
          child: Text(
            l10n.searchResultCount(results.total),
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w500,
              color: AppTokens.inkMuted,
              tabular: true,
            ),
          ),
        ),
        Flexible(
          child: ListView.separated(
            controller: _scrollController,
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: AppTokens.space2),
            itemCount: results.hits.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              indent: AppTokens.space5,
              endIndent: AppTokens.space5,
              color: AppTokens.borderSubtle,
            ),
            itemBuilder: (context, index) {
              final hit = results.hits[index];
              final selected = index == _selected;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space3,
                  vertical: 2,
                ),
                child: Material(
                  color: selected ? AppTokens.activeBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => _openHit(hit),
                    onHover: (hovered) {
                      if (hovered && _selected != index) {
                        setState(() => _selected = index);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space3,
                        vertical: AppTokens.space2 + 2,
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
                              const SizedBox(width: AppTokens.space2),
                              Text(
                                'L${hit.line}',
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  weight: FontWeight.w500,
                                  color: selected
                                      ? AppTokens.accentPrimary
                                      : AppTokens.inkMuted,
                                  tabular: true,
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
