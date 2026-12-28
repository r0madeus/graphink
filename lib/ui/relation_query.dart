import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../l10n/relation_labels.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// "Locus Bases"-style query view over typed relations in the graph.
class RelationQueryOverlay extends StatefulWidget {
  const RelationQueryOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  State<RelationQueryOverlay> createState() => _RelationQueryOverlayState();
}

class _RelationQueryOverlayState extends State<RelationQueryOverlay> {
  String? _type;
  bool _qualifiedOnly = false;
  final TextEditingController _filterController = TextEditingController();

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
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
          if (_qualifiedOnly && (edge.note == null || edge.note!.isEmpty)) {
            return false;
          }
          if (query.isNotEmpty) {
            final source =
                graph.nodes[edge.sourceId]?.label.toLowerCase() ?? '';
            final target =
                graph.nodes[edge.targetId]?.label.toLowerCase() ?? '';
            final type = (edge.rawType ?? '').toLowerCase();
            final note = (edge.note ?? '').toLowerCase();
            if (!source.contains(query) &&
                !target.contains(query) &&
                !type.contains(query) &&
                !note.contains(query)) {
              return false;
            }
          }
          return true;
        }).toList()..sort((a, b) {
          final typeA = a.rawType ?? '';
          final typeB = b.rawType ?? '';
          final byType = typeA.compareTo(typeB);
          if (byType != 0) return byType;
          final sourceA = graph.nodes[a.sourceId]?.label ?? a.sourceId;
          final sourceB = graph.nodes[b.sourceId]?.label ?? b.sourceId;
          return sourceA.compareTo(sourceB);
        });

    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(300.0, 680.0),
        constraints: const BoxConstraints(maxHeight: 620),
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
                AppTokens.space2,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.relationQueryTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    l10n.relationQueryCount(rows.length),
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: 15,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: isTouchLayout(context) ? 44 : 34,
                      minHeight: isTouchLayout(context) ? 44 : 34,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Padding(
              padding: const EdgeInsets.all(AppTokens.space3),
              child: TextField(
                controller: _filterController,
                onChanged: (_) => setState(() {}),
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  prefixIcon: const Icon(LucideIcons.search, size: 14),
                  hintText: l10n.relationQueryFilterHint,
                  isDense: true,
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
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
                horizontal: AppTokens.space3,
                vertical: AppTokens.space1,
              ),
              child: Row(
                children: [
                  Switch(
                    value: _qualifiedOnly,
                    onChanged: (value) =>
                        setState(() => _qualifiedOnly = value),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Text(
                    l10n.relationQueryQualifiedOnly,
                    style: AppTheme.ui(size: AppTokens.textMeta),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Flexible(
              child: rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppTokens.space4),
                      child: Text(
                        l10n.relationQueryEmpty,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final edge = rows[index];
                        final source =
                            graph.nodes[edge.sourceId]?.label ?? edge.sourceId;
                        final target =
                            graph.nodes[edge.targetId]?.label ?? edge.targetId;
                        final signal = edge.category.isSignal;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.space3,
                            vertical: AppTokens.space2,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: AppTokens.border,
                                width: 1,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    widget.onClose();
                                    if (graph.nodes.containsKey(
                                      edge.sourceId,
                                    )) {
                                      controller.selectNode(edge.sourceId);
                                    }
                                  },
                                  child: Text(
                                    source,
                                    style: AppTheme.ui(
                                      size: AppTokens.textBody,
                                      weight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppTokens.space2,
                                ),
                                child: Text(
                                  edge.rawType != null
                                      ? localizedRelationLabel(
                                          l10n,
                                          edge.rawType!,
                                        )
                                      : '→',
                                  style: AppTheme.mono(
                                    size: AppTokens.textKicker,
                                    color: signal
                                        ? AppTokens.signalRec
                                        : AppTokens.inkSecondary,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    widget.onClose();
                                    if (graph.nodes.containsKey(
                                      edge.targetId,
                                    )) {
                                      controller.selectNode(edge.targetId);
                                    }
                                  },
                                  child: Text(
                                    target,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.ui(
                                      size: AppTokens.textBody,
                                      color:
                                          graph.nodes[edge.targetId]?.isGhost ==
                                              true
                                          ? AppTokens.inkMuted
                                          : AppTokens.inkPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _typeChip(String label, String? type) {
    final active = _type == type;
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.space1),
      child: InkWell(
        onTap: () => setState(() => _type = type),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2,
            vertical: AppTokens.space1,
          ),
          decoration: BoxDecoration(
            color: active ? AppTokens.elevated : Colors.transparent,
            border: Border.all(
              color: active ? AppTokens.borderStrong : AppTokens.border,
              width: 1,
            ),
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          ),
          child: Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
              weight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
