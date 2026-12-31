import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/bridge/generated/api/vault_api.dart' as vault_bridge;
import '../core/locus_core.dart';
import '../core/vault_attachment_health.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Obsidian-style "Manage vaults" modal: 2-column vault switcher on desktop,
/// stacked on mobile, with form validation, folder picker, backup/restore
/// progress, and clickable Vault Health diagnostics.
class VaultManagerOverlay extends StatefulWidget {
  const VaultManagerOverlay({
    required this.controller,
    required this.onClose,
    required this.onOpenVault,
    this.startHealth = false,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final Future<void> Function() onOpenVault;
  final bool startHealth;

  @override
  State<VaultManagerOverlay> createState() => _VaultManagerOverlayState();
}

class _VaultManagerOverlayState extends State<VaultManagerOverlay> {
  final TextEditingController _nameController = TextEditingController();
  late final TextEditingController _parentController;
  bool _busy = false;
  bool _safetyBusy = false;
  String? _nameError;
  String? _parentError;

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
    if (widget.startHealth) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkHealth();
      });
    }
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
    bool allowFolderPicker = false,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(title),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(labelText: label),
                onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
              ),
            ),
            if (allowFolderPicker) ...[
              const SizedBox(width: AppTokens.space1),
              IconButton(
                tooltip: l10n.vaultBrowseFolder,
                iconSize: 16,
                onPressed: () async {
                  try {
                    final picked = await getDirectoryPath();
                    if (picked != null && picked.isNotEmpty) {
                      controller.text = picked;
                    }
                  } catch (_) {}
                },
                icon: Icon(
                  LucideIcons.folderOpen,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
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
        if (_parentError != null) setState(() => _parentError = null);
      }
    } catch (_) {
      // File picker unavailable (tests/headless): user can type the path.
    }
  }

  Future<void> _createVault() async {
    final l10n = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    final parent = _parentController.text.trim();
    if (_busy) return;
    setState(() {
      _nameError = name.isEmpty ? l10n.vaultNameRequired : null;
      _parentError = parent.isEmpty ? l10n.vaultParentRequired : null;
    });
    if (name.isEmpty || parent.isEmpty) return;

    setState(() => _busy = true);
    try {
      final created = await widget.controller.createVault(parent, name);
      if (!mounted) return;
      if (created) {
        _nameController.clear();
        _notice(l10n.vaultCreatedNotice);
        widget.onClose();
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
    if (mounted) {
      widget.onClose();
    }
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
      allowFolderPicker: true,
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
        final docs = await getApplicationDocumentsDirectory();
        final dir = Directory(p.join(docs.path, 'Locus Backups'));
        await dir.create(recursive: true);
        final dest = _uniquePath(dir.path, '$base-backup-$stamp', '.zip');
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
      final preferredParent =
          !snapshot.isSample && snapshot.rootPath.trim().isNotEmpty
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
      final unusedAttachments = VaultAttachmentHealth.findUnusedAttachments(
        vaultRoot: root,
        notes: widget.controller.snapshot.notes,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => _VaultHealthDialog(
          report: report,
          unusedAttachments: unusedAttachments,
          onTrashAttachment: (relativePath) async {
            try {
              await widget.controller.trashEntry(relativePath);
              return true;
            } catch (_) {
              return false;
            }
          },
          onOpenNote: (relativePath) async {
            Navigator.of(dialogContext).pop();
            widget.onClose();
            await widget.controller.openNoteByPath(
              relativePath,
              openDrawer: true,
            );
          },
          onCreateMissingNote: (targetTitle) async {
            Navigator.of(dialogContext).pop();
            widget.onClose();
            await widget.controller.createNote(
              title: targetTitle,
              openDrawer: true,
            );
          },
        ),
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
    final touch = isTouchLayout(context);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(300.0, 780.0),
        constraints: const BoxConstraints(maxHeight: 680),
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
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space5),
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
                    LucideIcons.folderKanban,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Text(
                      l10n.vaultManagerTitle,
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
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 600;
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTokens.surface,
                              border: Border(
                                right: BorderSide(
                                  color: AppTokens.borderSubtle,
                                  width: 0.75,
                                ),
                              ),
                            ),
                            child: _buildVaultList(
                              context,
                              l10n,
                              controller,
                              paths,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 6,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppTokens.space5),
                            child: _buildActionsPane(l10n, wide: true),
                          ),
                        ),
                      ],
                    );
                  }
                  return ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(AppTokens.space5),
                    children: [
                      _buildActionsPane(l10n, wide: false),
                      const SizedBox(height: AppTokens.space5),
                      Divider(height: 1, color: AppTokens.borderSubtle),
                      const SizedBox(height: AppTokens.space4),
                      if (paths.isEmpty)
                        Text(
                          l10n.vaultManagerEmpty,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkMuted,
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
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVaultList(
    BuildContext context,
    AppLocalizations l10n,
    WorkspaceController controller,
    List<String> paths,
  ) {
    if (paths.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space5),
        child: Text(
          l10n.vaultManagerEmpty,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppTokens.space5),
      children: [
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
    );
  }

  Widget _buildActionsPane(AppLocalizations l10n, {required bool wide}) {
    final nameField = TextField(
      controller: _nameController,
      style: AppTheme.ui(size: AppTokens.textMeta),
      onChanged: (_) {
        if (_nameError != null) setState(() => _nameError = null);
      },
      onSubmitted: (_) => _createVault(),
      decoration: InputDecoration(
        isDense: true,
        labelText: l10n.vaultNameLabel,
        errorText: _nameError,
      ),
    );

    final parentRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _parentController,
            style: AppTheme.ui(size: AppTokens.textMeta),
            onChanged: (_) {
              if (_parentError != null) setState(() => _parentError = null);
            },
            onSubmitted: (_) => _createVault(),
            decoration: InputDecoration(
              isDense: true,
              labelText: l10n.vaultParentLabel,
              errorText: _parentError,
            ),
          ),
        ),
        const SizedBox(width: AppTokens.space1),
        IconButton(
          tooltip: l10n.vaultBrowseFolder,
          iconSize: AppTokens.iconSm,
          onPressed: _browseParent,
          icon: Icon(LucideIcons.folderOpen, color: AppTokens.inkSecondary),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppTokens.space4),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.vaultCreateTitle,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: FontWeight.w600,
                  color: AppTokens.inkSecondary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              nameField,
              const SizedBox(height: AppTokens.space3),
              parentRow,
              const SizedBox(height: AppTokens.space3),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  FilledButton(
                    onPressed: _busy ? null : _createVault,
                    child: _busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l10n.vaultCreateAction),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await widget.onOpenVault();
                      if (mounted) widget.onClose();
                    },
                    icon: const Icon(
                      LucideIcons.folderOpen,
                      size: AppTokens.iconSm,
                    ),
                    label: Text(l10n.vaultOpenFolder),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.space4),
        Container(
          padding: const EdgeInsets.all(AppTokens.space4),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.vaultSafetyTitle,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: FontWeight.w600,
                  color: AppTokens.inkSecondary,
                ),
              ),
              const SizedBox(height: AppTokens.space1),
              Text(
                l10n.vaultSafetyDescription,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  OutlinedButton.icon(
                    onPressed: _safetyBusy ? null : _backupVault,
                    icon: _safetyBusy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          )
                        : const Icon(
                            LucideIcons.download,
                            size: AppTokens.iconSm,
                          ),
                    label: Text(l10n.vaultBackupAction),
                  ),
                  OutlinedButton.icon(
                    onPressed: _safetyBusy ? null : _restoreBackup,
                    icon: const Icon(
                      LucideIcons.upload,
                      size: AppTokens.iconSm,
                    ),
                    label: Text(l10n.vaultRestoreAction),
                  ),
                  OutlinedButton.icon(
                    onPressed: _safetyBusy ? null : _checkHealth,
                    icon: const Icon(
                      LucideIcons.shieldCheck,
                      size: AppTokens.iconSm,
                    ),
                    label: Text(l10n.vaultHealthAction),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vaultRow(
    BuildContext context,
    AppLocalizations l10n,
    String path, {
    required bool isActive,
  }) {
    final name = p.basename(path);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space2),
      child: Material(
        color: isActive ? AppTokens.activeBg : AppTokens.canvas,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: isActive ? null : () => _openVault(path),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space3,
            ),
            decoration: BoxDecoration(
              border: Border.all(
                color: isActive
                    ? AppTokens.accentPrimary.withValues(alpha: 0.45)
                    : AppTokens.borderSubtle,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Row(
              children: [
                Icon(
                  isActive ? LucideIcons.folderOpen : LucideIcons.folder,
                  size: AppTokens.iconSm,
                  color: isActive
                      ? AppTokens.accentPrimary
                      : AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space3),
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
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTokens.activeBg,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusFull,
                                ),
                              ),
                              child: Text(
                                l10n.vaultActiveBadge,
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  weight: FontWeight.w600,
                                  color: AppTokens.accentPrimary,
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
                PopupMenuButton<String>(
                  tooltip: l10n.actionsLabel,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    LucideIcons.moreHorizontal,
                    size: AppTokens.iconSm,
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
                    if (!isActive) ...[
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem<String>(
                        value: 'remove',
                        height: 34,
                        child: Text(l10n.vaultRemoveAction),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VaultHealthDialog extends StatefulWidget {
  const _VaultHealthDialog({
    required this.report,
    required this.onOpenNote,
    required this.onCreateMissingNote,
    this.unusedAttachments = const <String>[],
    this.onTrashAttachment,
  });

  final vault_bridge.VaultHealthReport report;
  final Future<void> Function(String relativePath) onOpenNote;
  final Future<void> Function(String targetTitle) onCreateMissingNote;
  final List<String> unusedAttachments;
  final Future<bool> Function(String relativePath)? onTrashAttachment;

  @override
  State<_VaultHealthDialog> createState() => _VaultHealthDialogState();
}

class _VaultHealthDialogState extends State<_VaultHealthDialog> {
  String? _filterKind;
  final Set<String> _trashed = <String>{};

  String _issueLabel(AppLocalizations l10n, String kind) {
    return switch (kind) {
      'broken_link' => l10n.vaultHealthIssueBrokenLink,
      'missing_attachment' => l10n.vaultHealthIssueMissingAttachment,
      'orphan_note' => l10n.vaultHealthIssueOrphan,
      'empty_note' => l10n.vaultHealthIssueEmpty,
      'unused_attachment' => l10n.vaultHealthIssueUnusedAttachment,
      _ => kind,
    };
  }

  Color _issueColor(String kind) {
    return switch (kind) {
      'broken_link' || 'missing_attachment' => AppTokens.signalRec,
      'orphan_note' ||
      'empty_note' ||
      'unused_attachment' => AppTokens.statusWarn,
      _ => AppTokens.inkSecondary,
    };
  }

  Widget _filterChip(String label, String? kind, Color accent) {
    final active = _filterKind == kind;
    return Material(
      color: active
          ? AppTokens.activeBg
          : AppTokens.elevated.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: () => setState(() => _filterKind = kind),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space1 + 2,
          ),
          child: Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? accent : AppTokens.inkSecondary,
              tabular: true,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final report = widget.report;
    final unusedNow = widget.unusedAttachments
        .where((path) => !_trashed.contains(path))
        .toList(growable: false);
    final allIssues = <vault_bridge.VaultHealthIssue>[
      ...report.issues,
      for (final path in unusedNow)
        vault_bridge.VaultHealthIssue(
          kind: 'unused_attachment',
          sourcePath: path,
          target: '',
          detail: '',
        ),
    ];
    final filtered = _filterKind == null
        ? allIssues
        : allIssues
              .where((issue) => issue.kind == _filterKind)
              .toList(growable: false);
    final shown = filtered.take(100).toList(growable: false);
    final hasMore = filtered.length > shown.length;

    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(
        l10n.vaultHealthTitle,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 96).clamp(280.0, 560.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.vaultHealthSummary(report.noteCount, report.fileCount),
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
                tabular: true,
              ),
            ),
            const SizedBox(height: AppTokens.space3),
            Wrap(
              spacing: AppTokens.space1 + 2,
              runSpacing: AppTokens.space1 + 2,
              children: [
                _filterChip(
                  '${l10n.vaultHealthFilterAll} (${allIssues.length})',
                  null,
                  AppTokens.accentPrimary,
                ),
                _filterChip(
                  l10n.vaultHealthBrokenLinks(report.brokenLinkCount),
                  'broken_link',
                  report.brokenLinkCount > 0
                      ? AppTokens.signalRec
                      : AppTokens.statusOk,
                ),
                _filterChip(
                  l10n.vaultHealthMissingAttachments(
                    report.missingAttachmentCount,
                  ),
                  'missing_attachment',
                  report.missingAttachmentCount > 0
                      ? AppTokens.signalRec
                      : AppTokens.statusOk,
                ),
                _filterChip(
                  l10n.vaultHealthOrphans(report.orphanNoteCount),
                  'orphan_note',
                  report.orphanNoteCount > 0
                      ? AppTokens.statusWarn
                      : AppTokens.statusOk,
                ),
                _filterChip(
                  l10n.vaultHealthEmptyNotes(report.emptyNoteCount),
                  'empty_note',
                  report.emptyNoteCount > 0
                      ? AppTokens.statusWarn
                      : AppTokens.statusOk,
                ),
                if (widget.unusedAttachments.isNotEmpty)
                  _filterChip(
                    l10n.vaultHealthUnusedAttachments(unusedNow.length),
                    'unused_attachment',
                    unusedNow.isNotEmpty
                        ? AppTokens.statusWarn
                        : AppTokens.statusOk,
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.space3),
            if (filtered.isEmpty)
              Text(
                l10n.vaultHealthNoIssues,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.statusOk,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: shown.length + (hasMore ? 1 : 0),
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: AppTokens.borderSubtle),
                  itemBuilder: (context, index) {
                    if (index >= shown.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppTokens.space2,
                        ),
                        child: Text(
                          l10n.vaultHealthMoreIssues(
                            filtered.length - shown.length,
                          ),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                            tabular: true,
                          ),
                        ),
                      );
                    }
                    final issue = shown[index];
                    final target = issue.target.isEmpty
                        ? ''
                        : ' → ${issue.target}';
                    final color = _issueColor(issue.kind);
                    final isUnused = issue.kind == 'unused_attachment';
                    final canOpenSource =
                        !isUnused && issue.sourcePath.trim().isNotEmpty;
                    final canCreateTarget =
                        issue.kind == 'broken_link' &&
                        issue.target.trim().isNotEmpty;
                    return Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        hoverColor: AppTokens.hoverBg,
                        onTap: canOpenSource
                            ? () => widget.onOpenNote(issue.sourcePath)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppTokens.space2,
                            horizontal: AppTokens.space2,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsets.only(
                                  right: AppTokens.space2,
                                ),
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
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
                              ),
                              if (isUnused)
                                IconButton(
                                  tooltip: l10n.vaultHealthTrashAttachment,
                                  iconSize: AppTokens.iconSm,
                                  onPressed: widget.onTrashAttachment == null
                                      ? null
                                      : () async {
                                          final ok =
                                              await widget.onTrashAttachment!(
                                                issue.sourcePath,
                                              );
                                          if (ok && mounted) {
                                            setState(
                                              () => _trashed.add(
                                                issue.sourcePath,
                                              ),
                                            );
                                          }
                                        },
                                  icon: Icon(
                                    LucideIcons.trash2,
                                    color: AppTokens.inkMuted,
                                  ),
                                )
                              else if (canCreateTarget)
                                TextButton(
                                  onPressed: () =>
                                      widget.onCreateMissingNote(issue.target),
                                  child: Text(
                                    l10n.vaultHealthCreateNote,
                                    style: AppTheme.ui(
                                      size: AppTokens.textKicker,
                                      color: AppTokens.accentPrimary,
                                    ),
                                  ),
                                )
                              else if (canOpenSource)
                                Icon(
                                  LucideIcons.arrowUpRight,
                                  size: AppTokens.iconSm,
                                  color: AppTokens.inkMuted,
                                ),
                            ],
                          ),
                        ),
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
