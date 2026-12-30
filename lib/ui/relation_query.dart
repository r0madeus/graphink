import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../l10n/relation_labels.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

enum _RelationSortColumn { source, relation, target, condition }

/// "Locus Bases"-style query view over typed relations in the graph.
class RelationQueryOverlay extends StatefulWidget {
  const RelationQueryOverlay({
    required this.controller,
    required this.onClose,
    this.embedded = false,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final bool embedded;

  @override
  State<RelationQueryOverlay> createState() => _RelationQueryOverlayState();
}

class _RelationQueryOverlayState extends State<RelationQueryOverlay> {
  String? _type;
  bool _qualifiedOnly = false;
  _RelationSortColumn _sortColumn = _RelationSortColumn.relation;
  bool _sortAscending = true;
  final TextEditingController _filterController = TextEditingController();

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _toggleSort(_RelationSortColumn column) {
    setState(() {
      if (_sortColumn == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = column;
        _sortAscending = true;
      }
    });
  }

  Future<void> _openNode(
    BuildContext context,
    AppLocalizations l10n,
    String nodeId,
  ) async {
    final graph = widget.controller.graph;
    final node = graph.nodes[nodeId];
    if (node == null) return;
    if (node.isGhost) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(l10n.relationGhostCreateTitle(node.label)),
          content: Text(
            l10n.relationGhostCreateBody,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.vaultHealthCreateNote),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    if (!widget.embedded) {
      widget.onClose();
    }
    widget.controller.selectNode(nodeId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final graph = controller.graph;
    final query = _filterController.text.trim().toLowerCase();

    final rows =
        graph.edges.where((edge) {
          if (_type != null && edge.rawType != _type) return false;
          if (_qualifiedOnly && (edge.note == null || edge.note!.trim().isEmpty)) {
            return false;
          }
          if (query.isNotEmpty) {
            final source =
                graph.nodes[edge.sourceId]?.label.toLowerCase() ?? '';
            final target =
                graph.nodes[edge.targetId]?.label.toLowerCase() ?? '';
            final rawType = (edge.rawType ?? '').toLowerCase();
            final localizedType = edge.rawType != null
                ? localizedRelationLabel(l10n, edge.rawType!).toLowerCase()
                : '';
            final note = (edge.note ?? '').toLowerCase();
            if (!source.contains(query) &&
                !target.contains(query) &&
                !rawType.contains(query) &&
                !localizedType.contains(query) &&
                !note.contains(query)) {
              return false;
            }
          }
          return true;
        }).toList()..sort((a, b) {
          final sourceA = graph.nodes[a.sourceId]?.label ?? a.sourceId;
          final sourceB = graph.nodes[b.sourceId]?.label ?? b.sourceId;
          final targetA = graph.nodes[a.targetId]?.label ?? a.targetId;
          final targetB = graph.nodes[b.targetId]?.label ?? b.targetId;
          final relA = a.rawType != null
              ? localizedRelationLabel(l10n, a.rawType!)
              : '';
          final relB = b.rawType != null
              ? localizedRelationLabel(l10n, b.rawType!)
              : '';
          final condA = a.note ?? '';
          final condB = b.note ?? '';
          var cmp = switch (_sortColumn) {
            _RelationSortColumn.source => sourceA.compareTo(sourceB),
            _RelationSortColumn.relation => relA.compareTo(relB),
            _RelationSortColumn.target => targetA.compareTo(targetB),
            _RelationSortColumn.condition => condA.compareTo(condB),
          };
          if (cmp == 0) cmp = sourceA.compareTo(sourceB);
          return _sortAscending ? cmp : -cmp;
        });

    final touch = isTouchLayout(context);
    final headerCountBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppTokens.elevated.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      ),
      child: Text(
        l10n.relationQueryCount(rows.length),
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w600,
          color: AppTokens.inkSecondary,
          tabular: true,
        ),
      ),
    );

    final sharedFilterAndTable = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.space4,
          AppTokens.space3,
          AppTokens.space4,
          AppTokens.space2,
        ),
        child: TextField(
          controller: _filterController,
          autofocus: !widget.embedded,
          onChanged: (_) => setState(() {}),
          style: AppTheme.ui(size: AppTokens.textMeta),
          decoration: InputDecoration(
            prefixIcon: const Icon(LucideIcons.search, size: AppTokens.iconSm),
            hintText: l10n.relationQueryFilterHint,
            isDense: true,
            suffixIcon: _filterController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.close,
                    iconSize: AppTokens.iconXs,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    onPressed: () {
                      _filterController.clear();
                      setState(() {});
                    },
                    icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
          ),
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
        child: Row(
          children: [
            _typeChip(l10n.relationQueryAllTypes, null),
            for (final type in graph.relationTypes)
              _typeChip(localizedRelationLabel(l10n, type), type),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space4,
          vertical: AppTokens.space2,
        ),
        child: Row(
          children: [
            Switch(
              value: _qualifiedOnly,
              onChanged: (value) => setState(() => _qualifiedOnly = value),
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              l10n.relationQueryQualifiedOnly,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ],
        ),
      ),
      Divider(height: 1, color: AppTokens.borderSubtle),
      Container(
        color: AppTokens.surface,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: _sortHeader(
                l10n.relationColSource,
                _RelationSortColumn.source,
              ),
            ),
            Expanded(
              flex: 2,
              child: _sortHeader(
                l10n.relationColRelation,
                _RelationSortColumn.relation,
              ),
            ),
            Expanded(
              flex: 3,
              child: _sortHeader(
                l10n.relationColTarget,
                _RelationSortColumn.target,
              ),
            ),
            Expanded(
              flex: 3,
              child: _sortHeader(
                l10n.relationColCondition,
                _RelationSortColumn.condition,
              ),
            ),
          ],
        ),
      ),
      Divider(height: 1, color: AppTokens.borderSubtle),
    ];

    if (widget.embedded) {
      return Material(
        color: AppTokens.canvas,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (_filterController.text.isNotEmpty) {
                _filterController.clear();
                setState(() {});
              }
            },
          },
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: touch
                    ? AppTokens.mobileTopBarHeight
                    : AppTokens.topBarHeight,
                padding: EdgeInsets.symmetric(
                  horizontal: touch ? AppTokens.space3 : AppTokens.space4,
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
                      LucideIcons.table2,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkSecondary,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Text(
                        l10n.relationQueryTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textBody,
                          weight: FontWeight.w600,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    headerCountBadge,
                  ],
                ),
              ),
              ...sharedFilterAndTable,
              Expanded(child: _buildRows(context, l10n, graph, rows)),
            ],
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(320.0, 780.0),
        constraints: const BoxConstraints(maxHeight: 640),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (_filterController.text.isNotEmpty) {
                _filterController.clear();
                setState(() {});
              } else {
                widget.onClose();
              }
            },
          },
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
                      LucideIcons.table2,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkSecondary,
                    ),
                    const SizedBox(width: AppTokens.space2 + 2),
                    Expanded(
                      child: Text(
                        l10n.relationQueryTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textSection,
                          weight: FontWeight.w600,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    headerCountBadge,
                    const SizedBox(width: AppTokens.space2),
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
              ...sharedFilterAndTable,
              Flexible(child: _buildRows(context, l10n, graph, rows)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sortHeader(String label, _RelationSortColumn column) {
    final active = _sortColumn == column;
    return InkWell(
      onTap: () => _toggleSort(column),
      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      hoverColor: AppTokens.hoverBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
                ),
              ),
            ),
            if (active) ...[
              const SizedBox(width: 4),
              Icon(
                _sortAscending
                    ? LucideIcons.arrowUp
                    : LucideIcons.arrowDown,
                size: AppTokens.iconXs,
                color: AppTokens.inkPrimary,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRows(
    BuildContext context,
    AppLocalizations l10n,
    GraphIndex graph,
    List<GraphEdge> rows,
  ) {
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space5),
        child: Text(
          l10n.relationQueryEmpty,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return ListView.builder(
      shrinkWrap: !widget.embedded,
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final edge = rows[index];
        final source = graph.nodes[edge.sourceId]?.label ?? edge.sourceId;
        final target = graph.nodes[edge.targetId]?.label ?? edge.targetId;
        final targetIsGhost = graph.nodes[edge.targetId]?.isGhost == true;
        final signal = edge.category.isSignal;
        final condition = (edge.note ?? '').trim();
        return _RelationRowTile(
          source: source,
          relation: edge.rawType != null
              ? localizedRelationLabel(l10n, edge.rawType!)
              : '→',
          target: target,
          condition: condition,
          signal: signal,
          targetIsGhost: targetIsGhost,
          onTapSource: () => _openNode(context, l10n, edge.sourceId),
          onTapTarget: () => _openNode(context, l10n, edge.targetId),
        );
      },
    );
  }

  Widget _typeChip(String label, String? type) {
    final active = _type == type;
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.space1 + 2),
      child: Material(
        color: active
            ? AppTokens.activeBg
            : AppTokens.elevated.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: () => setState(() => _type = type),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1 + 2,
            ),
            child: Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: active ? AppTokens.accentPrimary : AppTokens.inkSecondary,
                weight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RelationRowTile extends StatefulWidget {
  const _RelationRowTile({
    required this.source,
    required this.relation,
    required this.target,
    required this.condition,
    required this.signal,
    required this.targetIsGhost,
    required this.onTapSource,
    required this.onTapTarget,
  });

  final String source;
  final String relation;
  final String target;
  final String condition;
  final bool signal;
  final bool targetIsGhost;
  final VoidCallback onTapSource;
  final VoidCallback onTapTarget;

  @override
  State<_RelationRowTile> createState() => _RelationRowTileState();
}

class _RelationRowTileState extends State<_RelationRowTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _hovered ? AppTokens.hoverBg : Colors.transparent,
          border: Border(
            bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: InkWell(
                onTap: widget.onTapSource,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                child: Padding(
                  padding: const EdgeInsets.only(right: AppTokens.space2),
                  child: Text(
                    widget.source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(right: AppTokens.space2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2 + 2,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: widget.signal
                          ? AppTokens.signalRec.withValues(alpha: 0.14)
                          : AppTokens.activeBg,
                      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                    ),
                    child: Text(
                      widget.relation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w600,
                        color: widget.signal
                            ? AppTokens.signalRec
                            : AppTokens.accentPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: InkWell(
                onTap: widget.onTapTarget,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                child: Padding(
                  padding: const EdgeInsets.only(right: AppTokens.space2),
                  child: Text(
                    widget.target,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      color: widget.targetIsGhost
                          ? AppTokens.inkMuted
                          : AppTokens.inkPrimary,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                widget.condition.isEmpty ? '—' : widget.condition,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: widget.condition.isEmpty
                      ? AppTokens.inkMuted
                      : AppTokens.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
