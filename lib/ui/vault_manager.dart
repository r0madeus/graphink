import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/bridge/generated/api/vault_api.dart' as vault_bridge;
import '../core/locus_core.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Obsidian-style "Manage vaults" modal: create a vault, open a folder as a
/// vault, switch between recent vaults, rename/move/remove entries.
class VaultManagerOverlay extends StatefulWidget {
  const VaultManagerOverlay({
    required this.controller,
    required this.onClose,
    required this.onOpenVault,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final Future<void> Function() onOpenVault;

  @override
  State<VaultManagerOverlay> createState() => _VaultManagerOverlayState();
}

class _VaultManagerOverlayState extends State<VaultManagerOverlay> {
  final TextEditingController _nameController = TextEditingController();
  late final TextEditingController _parentController;
  bool _busy = false;
  bool _safetyBusy = false;

  @override
  void initState() {
    super.initState();
    final home =
        Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        '';
    final current = widget.controller.snapshot;
    final initialParent = current.isSample || current.rootPath.isEmpty
        ? home
        : p.dirname(current.rootPath);
    _parentController = TextEditingController(text: initialParent);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _parentController.dispose();
    super.dispose();
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
  }

  Future<String?> _promptText({
    required String title,
    required String label,
    required String initial,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 500), controller.dispose);
    if (result == null || result.trim().isEmpty) return null;
    return result.trim();
  }

  Future<void> _browseParent() async {
    try {
      final path = await getDirectoryPath();
      if (path != null && path.isNotEmpty) {
        _parentController.text = path;
      }
    } catch (_) {
      // File picker unavailable (tests/headless): user can type the path.
    }
  }

  Future<void> _createVault() async {
    final l10n = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    final parent = _parentController.text.trim();
    if (name.isEmpty || parent.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final created = await widget.controller.createVault(parent, name);
      if (!mounted) return;
      if (created) {
        _nameController.clear();
        _notice(l10n.vaultCreatedNotice);
      } else {
        _notice(l10n.vaultExistsError);
      }
    } catch (err) {
      if (mounted) _notice('${l10n.errorTitle}: $err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openVault(String path) async {
    if (!Directory(path).existsSync()) {
      _notice(AppLocalizations.of(context)!.errorTitle);
      return;
    }
    await widget.controller.openVaultDirectory(path);
  }

  Future<void> _renameVault(String path) async {
    final l10n = AppLocalizations.of(context)!;
    final newName = await _promptText(
      title: l10n.vaultRenameTitle,
      label: l10n.vaultNameLabel,
      initial: p.basename(path),
    );
    if (newName == null || !mounted) return;
    try {
      final ok = await widget.controller.renameVault(path, newName);
      _notice(ok ? l10n.vaultRenamedNotice : l10n.vaultExistsError);
    } catch (err) {
      _notice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _moveVault(String path) async {
    final l10n = AppLocalizations.of(context)!;
    final newParent = await _promptText(
      title: l10n.vaultMoveTitle,
      label: l10n.vaultMoveParentLabel,
      initial: p.dirname(path),
    );
    if (newParent == null || !mounted) return;
    try {
      final ok = await widget.controller.moveVault(path, newParent);
      _notice(ok ? l10n.vaultMovedNotice : l10n.vaultExistsError);
    } catch (err) {
      _notice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _copyText(String text) async {
    final l10n = AppLocalizations.of(context)!;
    await Clipboard.setData(ClipboardData(text: text));
    _notice(l10n.copyPathDone);
  }

  Future<void> _copyVaultId(String path) async {
    try {
      final core = await LocusCore.ensureInitialized();
      final id = await core.ensureVaultId(p.normalize(path));
      await _copyText(id);
    } catch (err) {
      if (mounted) {
        _notice('${AppLocalizations.of(context)!.errorTitle}: $err');
      }
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }

  String _timestamp(DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  String _sanitizeName(String raw, String fallback) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    final trimmed = cleaned.replaceAll(RegExp(r'[- ]+$'), '').trim();
    if (trimmed.isEmpty) return fallback;
    return trimmed.length > 60 ? trimmed.substring(0, 60) : trimmed;
  }

  String _uniquePath(String parent, String stem, String extension) {
    var candidate = p.join(parent, '$stem$extension');
    var counter = 2;
    while (File(candidate).existsSync() || Directory(candidate).existsSync()) {
      candidate = p.join(parent, '$stem-$counter$extension');
      counter++;
    }
    return candidate;
  }

  bool _requireRealVault(AppLocalizations l10n) {
    final snapshot = widget.controller.snapshot;
    if (snapshot.isSample || snapshot.rootPath.trim().isEmpty) {
      _notice(l10n.vaultBackupRequiresVault);
      return false;
    }
    return true;
  }

  Future<void> _backupVault() async {
    if (_safetyBusy) return;
    final l10n = AppLocalizations.of(context)!;
    if (!_requireRealVault(l10n)) return;
    setState(() => _safetyBusy = true);
    try {
      final root = widget.controller.snapshot.rootPath;
      final core = await LocusCore.ensureInitialized();
      final vaultId = await core.ensureVaultId(p.normalize(root));
      final base = _sanitizeName(p.basename(root), 'locus-vault');
      final stamp = _timestamp(DateTime.now());
      vault_bridge.BackupInfo info;
      try {
        final dest = _uniquePath(
          p.dirname(root),
          '$base-backup-$stamp',
          '.zip',
        );
        info = await core.backupVault(vaultId, dest);
      } catch (_) {
        // Fallback to Documents if the vault parent folder is read-only.
        final docs = await getApplicationDocumentsDirectory();
        final dir = Directory(p.join(docs.path, 'Locus Backups'));
        await dir.create(recursive: true);
        final dest = _uniquePath(
          dir.path,
          '$base-backup-$stamp',
          '.zip',
        );
        info = await core.backupVault(vaultId, dest);
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(l10n.vaultBackupSuccessTitle),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  info.path,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
                const SizedBox(height: AppTokens.space2),
                Text(
                  l10n.vaultBackupSummary(
                    info.fileCount,
                    _formatBytes(info.totalBytes),
                  ),
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkSecondary,
                  ),
                ),
                if (info.skippedSymlinks > 0) ...[
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    l10n.vaultBackupSkippedSymlinks(info.skippedSymlinks),
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: info.path));
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                if (mounted) _notice(l10n.copyPathDone);
              },
              child: Text(l10n.vaultCopyPathAction),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    } catch (err) {
      if (mounted) _notice('${l10n.errorTitle}: $err');
    } finally {
      if (mounted) setState(() => _safetyBusy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_safetyBusy) return;
    final l10n = AppLocalizations.of(context)!;
    String? zipPath;
    try {
      const zipGroup = XTypeGroup(label: 'ZIP', extensions: <String>['zip']);
      final picked = await openFile(acceptedTypeGroups: const [zipGroup]);
      zipPath = picked?.path;
    } catch (err) {
      if (mounted) _notice('${l10n.errorTitle}: $err');
      return;
    }
    if (zipPath == null || zipPath.isEmpty || !mounted) return;
    setState(() => _safetyBusy = true);
    try {
      final core = await LocusCore.ensureInitialized();
      final snapshot = widget.controller.snapshot;
      final preferredParent = !snapshot.isSample &&
              snapshot.rootPath.trim().isNotEmpty
          ? p.dirname(snapshot.rootPath)
          : (Platform.environment['HOME'] ??
                Platform.environment['USERPROFILE'] ??
                Directory.current.path);
      final base = _sanitizeName(p.basenameWithoutExtension(zipPath), 'vault');
      final stamp = _timestamp(DateTime.now());
      final parents = <String>[preferredParent];
      try {
        final docs = await getApplicationDocumentsDirectory();
        if (!parents.contains(docs.path)) parents.add(docs.path);
      } catch (_) {}
      vault_bridge.RestoreInfo? restored;
      String? lastError;
      for (final parent in parents) {
        try {
          await Directory(parent).create(recursive: true);
          final target = _uniquePath(parent, '$base-restored-$stamp', '');
          restored = await core.restoreBackupZip(zipPath, target);
          break;
        } catch (err) {
          lastError = err.toString();
        }
      }
      if (restored == null) {
        throw FormatException(lastError ?? 'Restore failed');
      }
      if (!mounted) return;
      await widget.controller.openVaultDirectory(restored.path);
      if (!mounted) return;
      _notice(l10n.vaultRestoredNotice(p.basename(restored.path)));
      widget.onClose();
    } catch (err) {
      if (mounted) _notice('${l10n.errorTitle}: $err');
    } finally {
      if (mounted) setState(() => _safetyBusy = false);
    }
  }

  Future<void> _checkHealth() async {
    if (_safetyBusy) return;
    final l10n = AppLocalizations.of(context)!;
    if (!_requireRealVault(l10n)) return;
    setState(() => _safetyBusy = true);
    try {
      final core = await LocusCore.ensureInitialized();
      final root = widget.controller.snapshot.rootPath;
      final vaultId = await core.ensureVaultId(p.normalize(root));
      final report = await core.checkVaultHealth(vaultId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _VaultHealthDialog(report: report),
      );
    } catch (err) {
      if (mounted) _notice('${l10n.errorTitle}: $err');
    } finally {
      if (mounted) setState(() => _safetyBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final paths = <String>[...controller.recentVaultPaths];
    if (!controller.snapshot.isSample &&
        controller.snapshot.rootPath.isNotEmpty &&
        !paths.contains(controller.snapshot.rootPath)) {
      paths.insert(0, controller.snapshot.rootPath);
    }
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(300.0, 720.0),
        constraints: const BoxConstraints(maxHeight: 680),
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
                AppTokens.space4,
                AppTokens.space2,
                AppTokens.space2,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.vaultManagerTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textSection,
                        weight: FontWeight.w700,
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
                    icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(AppTokens.space4),
                children: [
                  Text(
                    l10n.vaultCreateTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w700,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _nameController,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: l10n.vaultNameLabel,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _parentController,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: l10n.vaultParentLabel,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space1),
                      IconButton(
                        tooltip: l10n.vaultBrowseFolder,
                        iconSize: 15,
                        onPressed: _browseParent,
                        icon: Icon(
                          LucideIcons.folderOpen,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(width: AppTokens.space1),
                      FilledButton(
                        onPressed: _busy ? null : _createVault,
                        child: Text(l10n.vaultCreateAction),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space3),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onOpenVault(),
                      icon: const Icon(LucideIcons.folderOpen, size: 14),
                      label: Text(l10n.vaultOpenFolder),
                    ),
                  ),
                  const SizedBox(height: AppTokens.space4),
                  const Divider(height: 1),
                  const SizedBox(height: AppTokens.space3),
                  Text(
                    l10n.vaultSafetyTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w700,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    l10n.vaultSafetyDescription,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  Wrap(
                    spacing: AppTokens.space2,
                    runSpacing: AppTokens.space2,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _safetyBusy ? null : _backupVault,
                        icon: const Icon(LucideIcons.download, size: 14),
                        label: Text(l10n.vaultBackupAction),
                      ),
                      OutlinedButton.icon(
                        onPressed: _safetyBusy ? null : _restoreBackup,
                        icon: const Icon(LucideIcons.upload, size: 14),
                        label: Text(l10n.vaultRestoreAction),
                      ),
                      OutlinedButton.icon(
                        onPressed: _safetyBusy ? null : _checkHealth,
                        icon: const Icon(LucideIcons.shieldCheck, size: 14),
                        label: Text(l10n.vaultHealthAction),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space4),
                  const Divider(height: 1),
                  const SizedBox(height: AppTokens.space3),
                  if (paths.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppTokens.space3),
                      child: Text(
                        l10n.vaultManagerEmpty,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    )
                  else
                    for (final path in paths)
                      _vaultRow(
                        context,
                        l10n,
                        path,
                        isActive:
                            !controller.snapshot.isSample &&
                            p.equals(controller.snapshot.rootPath, path),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vaultRow(
    BuildContext context,
    AppLocalizations l10n,
    String path, {
    required bool isActive,
  }) {
    final name = p.basename(path);
    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.space2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3,
        vertical: AppTokens.space2,
      ),
      decoration: BoxDecoration(
        color: isActive ? AppTokens.elevated : AppTokens.surface,
        border: Border.all(
          color: isActive ? AppTokens.borderStrong : AppTokens.border,
          width: 1,
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Row(
        children: [
          Icon(
            isActive ? LucideIcons.folderOpen : LucideIcons.folder,
            size: 16,
            color: isActive ? AppTokens.inkPrimary : AppTokens.inkMuted,
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name.isEmpty ? path : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isActive) ...[
                      const SizedBox(width: AppTokens.space2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.canvas,
                          border: Border.all(color: AppTokens.border),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusXs,
                          ),
                        ),
                        child: Text(
                          l10n.vaultActiveBadge,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  path,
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
          if (!isActive)
            TextButton(
              onPressed: () => _openVault(path),
              child: Text(
                l10n.vaultOpenAction,
                style: AppTheme.ui(size: AppTokens.textMeta),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: l10n.actionsLabel,
            iconSize: 14,
            padding: EdgeInsets.zero,
            icon: Icon(
              LucideIcons.moreHorizontal,
              color: AppTokens.inkMuted,
            ),
            onSelected: (action) {
              switch (action) {
                case 'open':
                  _openVault(path);
                case 'rename':
                  _renameVault(path);
                case 'move':
                  _moveVault(path);
                case 'copyPath':
                  _copyText(path);
                case 'copyId':
                  _copyVaultId(path);
                case 'remove':
                  widget.controller.removeRecentVault(path);
              }
            },
            itemBuilder: (context) => <PopupMenuEntry<String>>[
              if (!isActive)
                PopupMenuItem<String>(
                  value: 'open',
                  height: 34,
                  child: Text(l10n.vaultOpenAction),
                ),
              PopupMenuItem<String>(
                value: 'rename',
                height: 34,
                child: Text(l10n.vaultRenameAction),
              ),
              PopupMenuItem<String>(
                value: 'move',
                height: 34,
                child: Text(l10n.vaultMoveAction),
              ),
              PopupMenuItem<String>(
                value: 'copyPath',
                height: 34,
                child: Text(l10n.vaultCopyPathAction),
              ),
              PopupMenuItem<String>(
                value: 'copyId',
                height: 34,
                child: Text(l10n.vaultCopyIdAction),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem<String>(
                value: 'remove',
                height: 34,
                child: Text(l10n.vaultRemoveAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VaultHealthDialog extends StatelessWidget {
  const _VaultHealthDialog({required this.report});

  final vault_bridge.VaultHealthReport report;

  String _issueLabel(AppLocalizations l10n, String kind) {
    return switch (kind) {
      'broken_link' => l10n.vaultHealthIssueBrokenLink,
      'missing_attachment' => l10n.vaultHealthIssueMissingAttachment,
      'orphan_note' => l10n.vaultHealthIssueOrphan,
      'empty_note' => l10n.vaultHealthIssueEmpty,
      _ => kind,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final issues = report.issues;
    final shown = issues.take(100).toList(growable: false);
    final hasMore = issues.length > shown.length;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(l10n.vaultHealthTitle, style: AppTheme.heading(size: 16)),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 96).clamp(260.0, 520.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.vaultHealthSummary(report.noteCount, report.fileCount),
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space3,
              runSpacing: AppTokens.space1,
              children: [
                Text(
                  l10n.vaultHealthBrokenLinks(report.brokenLinkCount),
                  style: AppTheme.ui(size: AppTokens.textKicker),
                ),
                Text(
                  l10n.vaultHealthMissingAttachments(
                    report.missingAttachmentCount,
                  ),
                  style: AppTheme.ui(size: AppTokens.textKicker),
                ),
                Text(
                  l10n.vaultHealthOrphans(report.orphanNoteCount),
                  style: AppTheme.ui(size: AppTokens.textKicker),
                ),
                Text(
                  l10n.vaultHealthEmptyNotes(report.emptyNoteCount),
                  style: AppTheme.ui(size: AppTokens.textKicker),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space3),
            if (issues.isEmpty)
              Text(
                l10n.vaultHealthNoIssues,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.statusOk,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: shown.length + (hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    if (index >= shown.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          l10n.vaultHealthMoreIssues(
                            issues.length - shown.length,
                          ),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      );
                    }
                    final issue = shown[index];
                    final target = issue.target.isEmpty
                        ? ''
                        : ' → ${issue.target}';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_issueLabel(l10n, issue.kind)}$target',
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            issue.detail.isEmpty
                                ? issue.sourcePath
                                : '${issue.sourcePath} — ${issue.detail}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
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
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}
