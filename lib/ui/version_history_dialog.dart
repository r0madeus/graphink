import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bridge/generated/api/vault_api.dart' as vault_bridge;
import '../core/text_diff.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'line_diff_view.dart';

/// Version history dialog with a line-level green/red diff against the
/// current note and one-click restore.
class VersionHistoryDialog extends StatefulWidget {
  const VersionHistoryDialog({
    required this.controller,
    required this.entries,
    super.key,
  });

  final WorkspaceController controller;
  final List<vault_bridge.RecoveryEntry> entries;

  @override
  State<VersionHistoryDialog> createState() => _VersionHistoryDialogState();
}

class _VersionHistoryDialogState extends State<VersionHistoryDialog> {
  String? _selectedId;
  String? _snapshotContent;
  String? _error;
  bool _loading = false;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    if (widget.entries.isNotEmpty) {
      _select(widget.entries.first.id);
    }
  }

  Future<void> _select(String id) async {
    if (_selectedId == id && !_loading) return;
    setState(() {
      _selectedId = id;
      _loading = true;
      _error = null;
      _snapshotContent = null;
    });
    try {
      final content = await widget.controller.readHistoryVersion(id);
      if (!mounted || _selectedId != id) return;
      setState(() {
        _snapshotContent = content ?? '';
        _loading = false;
      });
    } catch (err) {
      if (!mounted || _selectedId != id) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  String _label(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  Future<void> _restore() async {
    final id = _selectedId;
    if (id == null || _restoring) return;
    setState(() => _restoring = true);
    try {
      await widget.controller.restoreHistoryVersion(id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) {
        setState(() {
          _restoring = false;
          _error = '$err';
        });
      }
    }
  }

  Widget _entryTile(
    AppLocalizations l10n,
    vault_bridge.RecoveryEntry entry, {
    bool compact = false,
  }) {
    final date = DateTime.fromMillisecondsSinceEpoch(entry.createdAtMs.toInt());
    final selected = entry.id == _selectedId;
    final label = _label(date);
    if (compact) {
      return Padding(
        padding: const EdgeInsets.only(right: AppTokens.space2),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: () => _select(entry.id),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space2,
            ),
            decoration: BoxDecoration(
              color: selected ? AppTokens.activeBg : AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border(
                bottom: BorderSide(
                  color: selected
                      ? AppTokens.accentPrimary
                      : AppTokens.borderSubtle,
                  width: selected ? 2 : 0.75,
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w600,
                    color: selected
                        ? AppTokens.accentPrimary
                        : AppTokens.inkSecondary,
                  ),
                ),
                Text(
                  '${entry.size} B',
                  style: AppTheme.ui(
                    size: AppTokens.textKicker - 0.5,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space1),
      child: Material(
        color: selected ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: () => _select(entry.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: AppTokens.space2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w600,
                    color: selected
                        ? AppTokens.accentPrimary
                        : AppTokens.inkSecondary,
                  ),
                ),
                Text(
                  '${entry.size} B',
                  style: AppTheme.ui(
                    size: AppTokens.textKicker - 0.5,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _diffPane(AppLocalizations l10n) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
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
    final snapshot = _snapshotContent ?? '';
    final current = widget.controller.selectedNode?.note?.rawContent ?? '';
    final diff = compactDiff(diffTextLines(snapshot, current), context: 2);
    final changed = diff.any((line) => line.type != DiffLineType.equal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              LucideIcons.gitCompare,
              size: AppTokens.iconXs,
              color: AppTokens.inkMuted,
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              l10n.historySnapshotLabel,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
            const SizedBox(width: AppTokens.space1),
            Icon(
              LucideIcons.arrowRight,
              size: AppTokens.iconXs,
              color: AppTokens.inkMuted,
            ),
            const SizedBox(width: AppTokens.space1),
            Text(
              l10n.historyCurrentLabel,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space2),
        Expanded(
          child: changed
              ? SingleChildScrollView(child: LineDiffView(lines: diff))
              : Center(
                  child: Text(
                    l10n.historyNoDiff,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final width = (MediaQuery.sizeOf(context).width - 48).clamp(300.0, 860.0);
    final entries = widget.entries;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(l10n.historyTitle),
      content: SizedBox(
        width: width,
        height: 480,
        child: entries.isEmpty
            ? Center(
                child: Text(
                  l10n.historyEmpty,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkMuted,
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 560) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 62,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: entries.length,
                            itemBuilder: (context, index) =>
                                _entryTile(l10n, entries[index], compact: true),
                          ),
                        ),
                        const SizedBox(height: AppTokens.space2),
                        Divider(height: 1, color: AppTokens.borderSubtle),
                        const SizedBox(height: AppTokens.space2),
                        Expanded(child: _diffPane(l10n)),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 220,
                        child: ListView.builder(
                          itemCount: entries.length,
                          itemBuilder: (context, index) =>
                              _entryTile(l10n, entries[index]),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space3),
                      VerticalDivider(width: 1, color: AppTokens.borderSubtle),
                      const SizedBox(width: AppTokens.space3),
                      Expanded(child: _diffPane(l10n)),
                    ],
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.close),
        ),
        FilledButton(
          onPressed: _selectedId == null || _restoring || _loading
              ? null
              : _restore,
          child: Text(l10n.historyRestore),
        ),
      ],
    );
  }
}
