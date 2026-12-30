import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/file_viewer_registry.dart';
import '../core/media_service.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'locus_ui.dart';
import 'responsive_utils.dart';
import 'video_surface.dart';

const Set<String> kAudioExtensions = <String>{
  '.mp3',
  '.m4a',
  '.wav',
  '.ogg',
  '.flac',
  '.opus',
  '.aac',
};

const Set<String> kVideoExtensions = <String>{'.mp4', '.webm', '.mkv', '.mov'};

/// Registers built-in audio and video viewers with [FileViewerRegistry].
void registerMediaFileViewers([FileViewerRegistry? registry]) {
  final target = registry ?? FileViewerRegistry.instance;
  target.register(
    FileViewerRegistration(
      id: 'builtin.audio',
      label: 'Audio Player',
      icon: LucideIcons.music,
      extensions: kAudioExtensions,
      builder: (context, controller, relativePath, fragment) => MediaPlayerView(
        controller: controller,
        relativePath: relativePath,
        isVideo: false,
        initialSeconds: MediaPlayerView.parseTimeFragment(fragment),
      ),
      inlineBuilder: (context, controller, relativePath, absolutePath) =>
          InlineMediaPlayerCard(
            controller: controller,
            relativePath: relativePath,
            absolutePath: absolutePath,
            isVideo: false,
          ),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.video',
      label: 'Video Player',
      icon: LucideIcons.video,
      extensions: kVideoExtensions,
      builder: (context, controller, relativePath, fragment) => MediaPlayerView(
        controller: controller,
        relativePath: relativePath,
        isVideo: true,
        initialSeconds: MediaPlayerView.parseTimeFragment(fragment),
      ),
      inlineBuilder: (context, controller, relativePath, absolutePath) =>
          InlineMediaPlayerCard(
            controller: controller,
            relativePath: relativePath,
            absolutePath: absolutePath,
            isVideo: true,
          ),
    ),
  );
}

/// Full-tab audio/video player with seek controls, `#t=<seconds>` deep-link
/// jumping, and 1-click `[mm:ss]` timestamp insertion into the active note.
class MediaPlayerView extends StatefulWidget {
  const MediaPlayerView({
    required this.controller,
    required this.relativePath,
    required this.isVideo,
    this.initialSeconds = 0,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;
  final bool isVideo;
  final int initialSeconds;

  /// Parses `t=125` or `02:05` from a wikilink fragment.
  static int parseTimeFragment(String? fragment) {
    if (fragment == null || fragment.trim().isEmpty) return 0;
    final clean = fragment.trim();
    final tMatch = RegExp(r'^t=(\d+)$', caseSensitive: false).firstMatch(clean);
    if (tMatch != null) {
      return int.tryParse(tMatch.group(1) ?? '') ?? 0;
    }
    final parsed = MediaService.parseTimestampSeconds(clean);
    if (parsed != null) return parsed;
    return int.tryParse(clean) ?? 0;
  }

  @override
  State<MediaPlayerView> createState() => _MediaPlayerViewState();
}

class _MediaPlayerViewState extends State<MediaPlayerView> {
  static const List<double> _speeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];
  double? _scrubSeconds;

  String get _absolutePath {
    if (p.isAbsolute(widget.relativePath)) return widget.relativePath;
    return p.join(widget.controller.snapshot.rootPath, widget.relativePath);
  }

  @override
  void initState() {
    super.initState();
    _applyInitialTimestamp();
  }

  @override
  void didUpdateWidget(covariant MediaPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativePath != widget.relativePath ||
        oldWidget.initialSeconds != widget.initialSeconds) {
      _scrubSeconds = null;
      _applyInitialTimestamp();
    }
  }

  void _applyInitialTimestamp() {
    if (widget.initialSeconds <= 0 || widget.isVideo) return;
    final abs = _absolutePath;
    final media = MediaService.instance;
    if (media.activeAbsolutePath == abs) {
      unawaited(media.seek(Duration(seconds: widget.initialSeconds)));
    } else {
      unawaited(
        media.playFile(abs, relativePath: widget.relativePath).then((ok) {
          if (ok) {
            return media.seek(Duration(seconds: widget.initialSeconds));
          }
        }),
      );
    }
  }

  Future<void> _insertTimestamp() async {
    final pos = MediaService.instance.activeAbsolutePath == _absolutePath
        ? MediaService.instance.position
        : Duration.zero;
    final tag = '[${MediaService.formatTimestamp(pos)}]';
    await Clipboard.setData(ClipboardData(text: tag));
    final activeNode = widget.controller.selectedNode;
    if (activeNode != null &&
        activeNode.note != null &&
        !widget.controller.snapshot.isSample) {
      await widget.controller.saveNoteById(
        activeNode.id,
        '${activeNode.note!.rawContent}\n- $tag ',
        exitEditMode: false,
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            tag,
            style: AppTheme.ui(size: AppTokens.textMeta, tabular: true),
          ),
        ),
      );
    }
  }

  Future<void> _openExternally() async {
    final abs = _absolutePath;
    if (!File(abs).existsSync()) return;
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[abs]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', <String>['/c', 'start', '', abs]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[abs]);
      }
    } catch (_) {}
  }

  void _cycleSpeed() {
    final media = MediaService.instance;
    final idx = _speeds.indexOf(media.playbackSpeed);
    final next = _speeds[(idx + 1) % _speeds.length];
    media.setPlaybackSpeed(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final media = MediaService.instance;
    final fileName = p.basename(widget.relativePath);
    final abs = _absolutePath;

    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        final isActive = media.activeAbsolutePath == abs;
        final isPlaying = isActive && media.isPlaying;
        final pos = isActive ? media.position : Duration.zero;
        final dur = isActive ? media.duration : Duration.zero;
        final maxSec = dur.inSeconds > 0
            ? dur.inSeconds.toDouble()
            : (pos.inSeconds + 60).toDouble();
        final displayedPos = _scrubSeconds != null
            ? Duration(seconds: _scrubSeconds!.round())
            : pos;

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            if (!widget.isVideo) ...{
              const SingleActivator(LogicalKeyboardKey.space): () => unawaited(
                media.togglePlayPause(abs, relativePath: widget.relativePath),
              ),
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
                if (isActive) {
                  unawaited(media.seek(pos - const Duration(seconds: 5)));
                }
              },
              const SingleActivator(LogicalKeyboardKey.arrowRight): () {
                if (isActive) {
                  unawaited(media.seek(pos + const Duration(seconds: 5)));
                }
              },
            },
          },
          child: Focus(
            child: Container(
              color: AppTokens.canvas,
              alignment: Alignment.center,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppTokens.space6),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: widget.isVideo ? 860 : 520,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(AppTokens.space6),
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                      border: Border.all(color: AppTokens.borderSubtle),
                      boxShadow: AppTheme.floatingShadow(),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: AppTokens.elevated,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                          ),
                          child: Icon(
                            widget.isVideo
                                ? LucideIcons.video
                                : LucideIcons.music,
                            size: AppTokens.iconLg,
                            color: AppTokens.accentPrimary,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space4),
                        Text(
                          fileName,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.heading(size: AppTokens.textSection),
                        ),
                        const SizedBox(height: AppTokens.space1),
                        Text(
                          widget.relativePath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space5),
                        if (widget.isVideo) ...[
                          SizedBox(
                            height: (MediaQuery.sizeOf(context).height * 0.5)
                                .clamp(220.0, 560.0),
                            child: LocusVideoSurface(
                              absolutePath: abs,
                              autoPlay: false,
                              startSeconds: widget.initialSeconds,
                              showControls: true,
                            ),
                          ),
                          const SizedBox(height: AppTokens.space4),
                          OutlinedButton.icon(
                            onPressed: () => unawaited(_openExternally()),
                            icon: const Icon(
                              LucideIcons.externalLink,
                              size: AppTokens.iconSm,
                            ),
                            label: Text(l10n.pdfOpenExternal),
                          ),
                        ] else ...[
                          Slider(
                            value: (_scrubSeconds ?? pos.inSeconds.toDouble())
                                .clamp(0.0, maxSec),
                            min: 0.0,
                            max: maxSec,
                            onChanged: isActive
                                ? (v) => setState(() => _scrubSeconds = v)
                                : null,
                            onChangeEnd: isActive
                                ? (v) {
                                    setState(() => _scrubSeconds = null);
                                    unawaited(
                                      media.seek(Duration(seconds: v.round())),
                                    );
                                  }
                                : null,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space1,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  MediaService.formatTimestamp(displayedPos),
                                  style: AppTheme.ui(
                                    size: AppTokens.textKicker,
                                    weight: FontWeight.w600,
                                    color: AppTokens.inkSecondary,
                                    tabular: true,
                                  ),
                                ),
                                Text(
                                  dur > Duration.zero
                                      ? MediaService.formatTimestamp(dur)
                                      : '--:--',
                                  style: AppTheme.ui(
                                    size: AppTokens.textKicker,
                                    weight: FontWeight.w500,
                                    color: AppTokens.inkMuted,
                                    tabular: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppTokens.space4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              LocusIconButton(
                                tooltip: '-10s',
                                icon: LucideIcons.rotateCcw,
                                onPressed: isActive
                                    ? () => unawaited(
                                        media.seek(
                                          pos - const Duration(seconds: 10),
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: AppTokens.space4),
                              Semantics(
                                button: true,
                                label: isPlaying
                                    ? l10n.mediaPause
                                    : l10n.mediaPlay,
                                child: Tooltip(
                                  message: isPlaying
                                      ? l10n.mediaPause
                                      : l10n.mediaPlay,
                                  child: Material(
                                    color: AppTokens.accentPrimary,
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusFull,
                                    ),
                                    child: InkWell(
                                      onTap: () => unawaited(
                                        media.togglePlayPause(
                                          abs,
                                          relativePath: widget.relativePath,
                                        ),
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusFull,
                                      ),
                                      child: SizedBox(
                                        width: 48,
                                        height: 48,
                                        child: Icon(
                                          isPlaying
                                              ? LucideIcons.pause
                                              : LucideIcons.play,
                                          size: AppTokens.iconMd,
                                          color: AppTokens.accentOnPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppTokens.space4),
                              LocusIconButton(
                                tooltip: '+10s',
                                icon: LucideIcons.rotateCw,
                                onPressed: isActive
                                    ? () => unawaited(
                                        media.seek(
                                          pos + const Duration(seconds: 10),
                                        ),
                                      )
                                    : null,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTokens.space5),
                          Wrap(
                            spacing: AppTokens.space2,
                            runSpacing: AppTokens.space2,
                            alignment: WrapAlignment.center,
                            children: [
                              OutlinedButton(
                                onPressed: _cycleSpeed,
                                child: Text(
                                  '${l10n.mediaSpeedLabel}: ${media.playbackSpeed}×',
                                  style: AppTheme.ui(
                                    size: AppTokens.textMeta,
                                    weight: FontWeight.w500,
                                    color: AppTokens.inkPrimary,
                                    tabular: true,
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => unawaited(_insertTimestamp()),
                                icon: const Icon(
                                  LucideIcons.clock,
                                  size: AppTokens.iconXs,
                                ),
                                label: Text(l10n.mediaInsertTimestamp),
                              ),
                              if (Platform.isLinux ||
                                  Platform.isWindows ||
                                  Platform.isMacOS)
                                OutlinedButton.icon(
                                  onPressed: () => unawaited(_openExternally()),
                                  icon: const Icon(
                                    LucideIcons.externalLink,
                                    size: AppTokens.iconXs,
                                  ),
                                  label: Text(l10n.pdfOpenExternal),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact inline audio/video player card rendered directly inside Markdown
/// notes when embedding `![[attachments/rec_....m4a]]` or `![[clip.mp4]]`.
class InlineMediaPlayerCard extends StatelessWidget {
  const InlineMediaPlayerCard({
    required this.controller,
    required this.relativePath,
    required this.absolutePath,
    required this.isVideo,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;
  final String absolutePath;
  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final media = MediaService.instance;
    final name = p.basename(relativePath);
    final touch = isTouchLayout(context);

    if (isVideo) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: AppTokens.space2),
        decoration: BoxDecoration(
          color: AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: AppTokens.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space2,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.video,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                  LocusIconButton(
                    tooltip: name,
                    icon: LucideIcons.maximize2,
                    compact: true,
                    onPressed: () => controller.requestOpenFile(relativePath),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: touch ? 200 : 280,
              child: LocusVideoSurface(
                absolutePath: absolutePath,
                autoPlay: false,
                showControls: true,
                borderRadius: 0,
              ),
            ),
          ],
        ),
      );
    }

    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        final isActive = media.activeAbsolutePath == absolutePath;
        final isPlaying = isActive && media.isPlaying;
        final pos = isActive ? media.position : Duration.zero;

        return Container(
          margin: const EdgeInsets.symmetric(vertical: AppTokens.space2),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(
              color: isPlaying
                  ? AppTokens.accentPrimary
                  : AppTokens.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: isPlaying ? l10n.mediaPause : l10n.mediaPlay,
                iconSize: AppTokens.iconMd,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: touch ? kMinTouchTarget : 34,
                  minHeight: touch ? kMinTouchTarget : 34,
                ),
                onPressed: () => unawaited(
                  media.togglePlayPause(
                    absolutePath,
                    relativePath: relativePath,
                  ),
                ),
                icon: Icon(
                  isPlaying ? LucideIcons.pause : LucideIcons.play,
                  color: AppTokens.accentPrimary,
                ),
              ),
              Icon(
                isVideo ? LucideIcons.video : LucideIcons.volume2,
                size: AppTokens.iconXs,
                color: AppTokens.inkMuted,
              ),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                MediaService.formatTimestamp(pos),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w600,
                  color: AppTokens.inkMuted,
                  tabular: true,
                ),
              ),
              const SizedBox(width: AppTokens.space1),
              LocusIconButton(
                tooltip: l10n.mediaInsertTimestamp,
                icon: LucideIcons.clock,
                compact: true,
                onPressed: () {
                  final tag = '[${MediaService.formatTimestamp(pos)}]';
                  unawaited(Clipboard.setData(ClipboardData(text: tag)));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: AppTokens.overlay,
                      content: Text(
                        tag,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          tabular: true,
                        ),
                      ),
                    ),
                  );
                },
              ),
              LocusIconButton(
                tooltip: name,
                icon: LucideIcons.maximize2,
                compact: true,
                onPressed: () => controller.requestOpenFile(relativePath),
              ),
            ],
          ),
        );
      },
    );
  }
}
