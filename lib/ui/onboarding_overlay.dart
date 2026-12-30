import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/notion_importer.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/mobile_vault_storage.dart';

/// Calm first-run welcome flow: pick a vault, try the sample vault or import a
/// Notion Markdown/CSV export.
class OnboardingOverlay extends StatefulWidget {
  const OnboardingOverlay({
    required this.controller,
    required this.onDone,
    super.key,
  });

  final WorkspaceController controller;
  final Future<void> Function() onDone;

  @override
  State<OnboardingOverlay> createState() => _OnboardingOverlayState();
}

class _OnboardingOverlayState extends State<OnboardingOverlay> {
  bool _busy = false;
  String? _error;

  Future<void> _chooseVault() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MobileVaultStorage.ensureStorageAccess();
      final selected = await getDirectoryPath(
        confirmButtonText: l10n.openFolder,
      );
      if (selected == null || selected.isEmpty || !mounted) return;
      final resolved = await MobileVaultStorage.resolveVaultPath(selected);
      await widget.controller.openVaultDirectory(resolved);
      if (mounted) await widget.onDone();
    } catch (err) {
      if (mounted) setState(() => _error = '${l10n.errorTitle}: $err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _trySample() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      widget.controller.loadSampleVault();
      if (mounted) await widget.onDone();
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importNotion() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      const zipGroup = XTypeGroup(label: 'ZIP', extensions: <String>['zip']);
      final zip = await openFile(acceptedTypeGroups: const [zipGroup]);
      if (zip == null || zip.path.isEmpty || !mounted) return;
      String parent;
      try {
        final docs = await getApplicationDocumentsDirectory();
        parent = docs.path;
      } catch (_) {
        parent =
            Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.systemTemp.path;
      }
      final base = p.basenameWithoutExtension(zip.path);
      final result = await NotionImporter.importZip(
        zipPath: zip.path,
        parentDir: parent,
        folderName: base.isEmpty ? 'Notion Import' : base,
      );
      await widget.controller.openVaultDirectory(result.vaultPath);
      if (mounted) await widget.onDone();
    } catch (err) {
      if (mounted) {
        setState(() => _error = l10n.onboardingImportFailed('$err'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _option({
    required IconData icon,
    required String title,
    required String detail,
    required VoidCallback? onTap,
    bool primary = false,
  }) {
    return Material(
      color: primary ? AppTokens.activeBg : AppTokens.surface,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        hoverColor: AppTokens.hoverBg,
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(AppTokens.space4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(
              color: primary
                  ? AppTokens.accentPrimary.withValues(alpha: 0.45)
                  : AppTokens.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: primary
                      ? AppTokens.accentPrimary.withValues(alpha: 0.14)
                      : AppTokens.elevated,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                child: Icon(
                  icon,
                  size: AppTokens.iconMd,
                  color: primary
                      ? AppTokens.accentPrimary
                      : AppTokens.inkSecondary,
                ),
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTheme.ui(
                        size: AppTokens.textBody,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: AppTokens.iconSm,
                color: AppTokens.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final width = (MediaQuery.sizeOf(context).width - 48).clamp(300.0, 560.0);
    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(AppTokens.space6),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppTokens.borderSubtle),
                    ),
                    child: Icon(
                      LucideIcons.compass,
                      size: AppTokens.iconLg,
                      color: AppTokens.accentPrimary,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.onboardingTitle,
                          style: AppTheme.heading(
                            size: AppTokens.textSection + 2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.onboardingSubtitle,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space5),
              _option(
                icon: LucideIcons.folderOpen,
                title: l10n.onboardingPickVault,
                detail: l10n.onboardingPickVaultDesc,
                primary: true,
                onTap: _chooseVault,
              ),
              const SizedBox(height: AppTokens.space2),
              _option(
                icon: LucideIcons.sparkles,
                title: l10n.onboardingTrySample,
                detail: l10n.onboardingTrySampleDesc,
                onTap: _trySample,
              ),
              const SizedBox(height: AppTokens.space2),
              _option(
                icon: LucideIcons.download,
                title: l10n.onboardingImportNotion,
                detail: l10n.onboardingImportNotionDesc,
                onTap: _importNotion,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppTokens.space3),
                Container(
                  padding: const EdgeInsets.all(AppTokens.space3),
                  decoration: BoxDecoration(
                    color: AppTokens.signalRec.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  ),
                  child: Text(
                    _error!,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.signalRec,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.space4),
              Row(
                children: [
                  if (_busy)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: _busy ? null : widget.onDone,
                    child: Text(
                      l10n.onboardingSkip,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
