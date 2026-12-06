import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../update/app_updater.dart';

/// Monochrome + REC in-app update dialog with streaming progress and
/// SHA-256 verification feedback.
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
  double _downloadProgress = 0.0;
  String? _error;
  UpdateCheckResult? _checkResult;
  UpdateDownloadResult? _downloadResult;

  @override
  void initState() {
    super.initState();
    _checkResult = widget.initialCheck;
    if (_checkResult == null) {
      _runCheck();
    }
  }

  Future<void> _runCheck() async {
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
        setState(() => _error = err.toString());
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
      _downloadProgress = 0.0;
      _error = null;
    });
    try {
      final downloaded = await widget.updater.downloadAndVerify(
        release,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
      );
      if (mounted) {
        setState(() => _downloadResult = downloaded);
      }
      await widget.updater.launchInstaller(downloaded.file);
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final check = _checkResult;
    final release = check?.release;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: const BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.download,
                    size: 15,
                    color: AppTokens.inkPrimary,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    l10n.updatesTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      weight: FontWeight.w600,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (check != null)
                    Text(
                      'v${check.currentVersion}',
                      style: AppTheme.mono(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppTokens.space4),
              if (_isChecking)
                Row(
                  children: [
                    const SizedBox(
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
              else if (_error != null)
                Container(
                  padding: const EdgeInsets.all(AppTokens.space3),
                  decoration: BoxDecoration(
                    color: AppTokens.canvas,
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    border: Border.all(color: AppTokens.signalRec, width: 1),
                  ),
                  child: Text(
                    _error!,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.signalRec,
                    ),
                  ),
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
                    constraints: const BoxConstraints(maxHeight: 160),
                    padding: const EdgeInsets.all(AppTokens.space3),
                    decoration: BoxDecoration(
                      color: AppTokens.canvas,
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      border: Border.all(color: AppTokens.border, width: 1),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        release.releaseNotes,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkSecondary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ],
                if (_isDownloading) ...[
                  const SizedBox(height: AppTokens.space3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    child: LinearProgressIndicator(
                      value: _downloadProgress > 0 ? _downloadProgress : null,
                      minHeight: 4,
                      backgroundColor: AppTokens.canvas,
                      color: AppTokens.accentPrimary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    l10n.downloadingProgress((_downloadProgress * 100).round()),
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ] else if (_downloadResult != null) ...[
                  const SizedBox(height: AppTokens.space3),
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.shieldCheck,
                        size: 14,
                        color: AppTokens.statusOk,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: Text(
                          _downloadResult!.checksumVerified
                              ? l10n.updateVerifiedReady
                              : l10n.updateDownloadedReady,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.statusOk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ] else
                Text(
                  l10n.upToDate,
                  style: AppTheme.ui(
                    size: AppTokens.textBody,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isDownloading
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(l10n.close),
                  ),
                  if (!_isChecking &&
                      !_isDownloading &&
                      check != null &&
                      check.hasUpdate &&
                      release != null) ...[
                    const SizedBox(width: AppTokens.space2),
                    FilledButton.icon(
                      onPressed: () => _downloadAndInstall(release),
                      icon: const Icon(LucideIcons.download, size: 14),
                      label: Text(
                        _downloadResult != null
                            ? l10n.openInstaller
                            : l10n.downloadUpdate,
                      ),
                    ),
                  ] else if (!_isChecking && !_isDownloading) ...[
                    const SizedBox(width: AppTokens.space2),
                    OutlinedButton(
                      onPressed: _runCheck,
                      child: Text(l10n.checkAgain),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
