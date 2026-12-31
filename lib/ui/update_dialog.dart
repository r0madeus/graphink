import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../update/app_updater.dart';
import 'responsive_utils.dart';

/// Monochrome + REC in-app update dialog with streaming progress,
/// cancellation, Markdown release notes, and SHA-256 verification feedback.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    required this.updater,
    this.initialCheck,
    super.key,
  });

  final AppUpdater updater;
  final UpdateCheckResult? initialCheck;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isChecking = false;
  bool _isDownloading = false;
  bool _cancelRequested = false;
  double _downloadProgress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _error;
  UpdateCheckResult? _checkResult;
  UpdateDownloadResult? _downloadResult;
  UpdateInstallOutcome? _installOutcome;

  @override
  void initState() {
    super.initState();
    _checkResult = widget.initialCheck;
    if (_checkResult == null && !widget.updater.runningInFlatpak) {
      _runCheck();
    }
  }

  String _formatError(Object err, AppLocalizations? l10n) {
    if (err is UpdateSignatureException) {
      return l10n?.updateSignatureInvalid ?? err.message;
    }
    if (err is UpdateCancelledException) {
      return l10n?.updateDownloadCancelled ?? err.message;
    }
    if (err is SocketException || err is http.ClientException) {
      return l10n?.updateNetworkError ?? err.toString();
    }
    return err.toString();
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = bytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }

  Future<void> _runCheck() async {
    if (widget.updater.runningInFlatpak) return;
    setState(() {
      _isChecking = true;
      _error = null;
    });
    try {
      final result = await widget.updater.checkForUpdates();
      if (mounted) {
        setState(() => _checkResult = result);
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = _formatError(err, AppLocalizations.of(context)));
      }
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  Future<void> _downloadAndInstall(UpdateReleaseInfo release) async {
    setState(() {
      _isDownloading = true;
      _cancelRequested = false;
      _downloadProgress = 0.0;
      _receivedBytes = 0;
      _totalBytes = 0;
      _error = null;
      _downloadResult = null;
      _installOutcome = null;
    });
    try {
      final downloaded = await widget.updater.downloadAndVerify(
        release,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
        onBytesProgress: (received, total) {
          if (mounted) {
            setState(() {
              _receivedBytes = received;
              _totalBytes = total;
            });
          }
        },
        isCancelled: () => _cancelRequested,
      );
      if (mounted) {
        setState(() => _downloadResult = downloaded);
      }
      await _installDownloaded(downloaded.file);
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _error = _formatError(err, l10n);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _cancelRequested = false;
        });
      }
    }
  }

  Future<void> _installExisting() async {
    final downloaded = _downloadResult;
    if (downloaded == null) return;
    setState(() {
      _error = null;
      _installOutcome = null;
    });
    try {
      await _installDownloaded(downloaded.file);
    } catch (err) {
      if (mounted) {
        setState(() => _error = _formatError(err, AppLocalizations.of(context)));
      }
    }
  }

  Future<void> _installDownloaded(File file) async {
    final outcome = await widget.updater.installDownloadedUpdate(file);
    if (mounted) {
      setState(() => _installOutcome = outcome);
    }
  }

  String _installOutcomeText(
    AppLocalizations l10n,
    UpdateInstallOutcome outcome,
  ) {
    return switch (outcome) {
      UpdateInstallOutcome.restarting => l10n.updateRestarting,
      UpdateInstallOutcome.installerOpened => l10n.updateInstallerOpened,
      UpdateInstallOutcome.manualFallback => l10n.updateManualInstall,
      UpdateInstallOutcome.unsupported => l10n.updateManualInstall,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final check = _checkResult;
    final release = check?.release;
    final touch = isTouchLayout(context);

    final progressLabel = _totalBytes > 0
        ? '${l10n.updateDownloadingBytes(_formatMb(_receivedBytes), _formatMb(_totalBytes))} (${(_downloadProgress * 100).round()}%)'
        : (_downloadProgress > 0
              ? l10n.downloadingProgress((_downloadProgress * 100).round())
              : l10n.updateDownloadingUnknown);

    return PopScope(
      canPop: !_isDownloading,
      child: Dialog(
        insetPadding: const EdgeInsets.all(AppTokens.space4),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
            boxShadow: AppTheme.elevatedShadow(),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppTokens.space5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.download,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkSecondary,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Text(
                        l10n.updatesTitle,
                        style: AppTheme.ui(
                          size: AppTokens.textSection,
                          weight: FontWeight.w600,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    if (check != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.elevated.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusFull,
                          ),
                        ),
                        child: Text(
                          'v${check.currentVersion}',
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            weight: FontWeight.w600,
                            color: AppTokens.inkSecondary,
                            tabular: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space2),
                    ],
                    IconButton(
                      tooltip: l10n.close,
                      iconSize: touch ? AppTokens.iconMd : AppTokens.iconSm,
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(
                        minWidth: touch ? kMinTouchTarget : 32,
                        minHeight: touch ? kMinTouchTarget : 32,
                      ),
                      onPressed: _isDownloading
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: Icon(LucideIcons.x, color: AppTokens.inkSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space4),
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppTokens.space3 + 2),
                    decoration: BoxDecoration(
                      color: AppTokens.signalRec.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      border: Border.all(
                        color: AppTokens.signalRec.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      _error!,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.signalRec,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTokens.space3),
                ],
                if (widget.updater.runningInFlatpak)
                  Text(
                    l10n.updatesManagedByFlathub,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      color: AppTokens.inkSecondary,
                      height: 1.45,
                    ),
                  )
                else if (_isChecking)
                  Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                      const SizedBox(width: AppTokens.space3),
                      Expanded(
                        child: Text(
                          l10n.checkingUpdates,
                          style: AppTheme.ui(
                            size: AppTokens.textBody,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (check != null && check.hasUpdate && release != null) ...[
                  Text(
                    l10n.updateVersionAvailable(release.tagName),
                    style: AppTheme.heading(size: AppTokens.textSection),
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    release.assetName,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  if (release.releaseNotes.isNotEmpty) ...[
                    const SizedBox(height: AppTokens.space3),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 200),
                      padding: const EdgeInsets.all(AppTokens.space4),
                      decoration: BoxDecoration(
                        color: AppTokens.surface,
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        border: Border.all(
                          color: AppTokens.borderSubtle,
                          width: 1,
                        ),
                      ),
                      child: SingleChildScrollView(
                        child: MarkdownBody(
                          data: release.releaseNotes,
                          selectable: true,
                          styleSheet: MarkdownStyleSheet(
                            p: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkSecondary,
                              height: 1.45,
                            ),
                            h1: AppTheme.heading(size: AppTokens.textBody),
                            h2: AppTheme.ui(
                              size: AppTokens.textBody,
                              weight: FontWeight.w700,
                              color: AppTokens.inkPrimary,
                            ),
                            h3: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w700,
                              color: AppTokens.inkPrimary,
                            ),
                            listBullet: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkMuted,
                            ),
                            code: AppTheme.mono(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkPrimary,
                            ),
                            codeblockDecoration: BoxDecoration(
                              color: AppTokens.codeBg,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (_isDownloading) ...[
                    const SizedBox(height: AppTokens.space4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                      child: LinearProgressIndicator(
                        value: _downloadProgress > 0 ? _downloadProgress : null,
                        minHeight: 5,
                        backgroundColor: AppTokens.elevated,
                        color: AppTokens.accentPrimary,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Text(
                      progressLabel,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkSecondary,
                        tabular: true,
                      ),
                    ),
                  ] else if (_downloadResult != null) ...[
                    const SizedBox(height: AppTokens.space3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space3,
                        vertical: AppTokens.space2 + 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.statusOk.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        border: Border.all(
                          color: AppTokens.statusOk.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.shieldCheck,
                            size: AppTokens.iconSm,
                            color: AppTokens.statusOk,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Expanded(
                            child: Text(
                              _downloadResult!.checksumVerified &&
                                      _downloadResult!.signatureVerified
                                  ? l10n.updateVerifiedReady
                                  : l10n.updateDownloadedReady,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                weight: FontWeight.w500,
                                color: AppTokens.statusOk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_installOutcome != null) ...[
                      const SizedBox(height: AppTokens.space2),
                      Text(
                        _installOutcomeText(l10n, _installOutcome!),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ] else if (_error == null)
                  Text(
                    l10n.upToDate,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                const SizedBox(height: AppTokens.space5),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppTokens.space2,
                  runSpacing: AppTokens.space2,
                  children: [
                    if (_isDownloading)
                      OutlinedButton(
                        onPressed: _cancelRequested
                            ? null
                            : () => setState(() => _cancelRequested = true),
                        child: Text(l10n.updateCancelDownload),
                      )
                    else
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(l10n.close),
                      ),
                    if (!widget.updater.runningInFlatpak &&
                        !_isChecking &&
                        !_isDownloading &&
                        check != null &&
                        check.hasUpdate &&
                        release != null)
                      FilledButton.icon(
                        onPressed:
                            _installOutcome ==
                                    UpdateInstallOutcome.restarting ||
                                _installOutcome ==
                                    UpdateInstallOutcome.installerOpened
                            ? null
                            : (_downloadResult != null
                                  ? _installExisting
                                  : () => _downloadAndInstall(release)),
                        icon: const Icon(
                          LucideIcons.download,
                          size: AppTokens.iconXs,
                        ),
                        label: Text(
                          _downloadResult != null
                              ? l10n.openInstaller
                              : l10n.downloadUpdate,
                        ),
                      )
                    else if (!widget.updater.runningInFlatpak &&
                        !_isChecking &&
                        !_isDownloading)
                      OutlinedButton(
                        onPressed: _runCheck,
                        child: Text(l10n.checkAgain),
                      ),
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
