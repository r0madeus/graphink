import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Embedded, GPU-accelerated video surface backed by media_kit/libmpv.
///
/// Used by the video viewer tab and inline `![[clip.mp4]]` note embeds.
class LocusVideoSurface extends StatefulWidget {
  const LocusVideoSurface({
    required this.absolutePath,
    this.autoPlay = false,
    this.startSeconds = 0,
    this.showControls = true,
    this.height,
    this.borderRadius,
    super.key,
  });

  final String absolutePath;
  final bool autoPlay;
  final int startSeconds;
  final bool showControls;
  final double? height;
  final double? borderRadius;

  @override
  State<LocusVideoSurface> createState() => _LocusVideoSurfaceState();
}

class _LocusVideoSurfaceState extends State<LocusVideoSurface> {
  Player? _player;
  VideoController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      if (!File(widget.absolutePath).existsSync()) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      MediaKit.ensureInitialized();
      final player = Player();
      final controller = VideoController(player);
      _player = player;
      _controller = controller;
      player.stream.error.listen((_) {
        if (mounted) setState(() => _failed = true);
      });
      final uri = widget.absolutePath.startsWith('http')
          ? widget.absolutePath
          : Uri.file(widget.absolutePath).toString();
      await player.open(Media(uri), play: widget.autoPlay);
      if (!mounted) return;
      if (widget.startSeconds > 0) {
        await player.seek(Duration(seconds: widget.startSeconds));
      }
      setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    final player = _player;
    _player = null;
    _controller = null;
    if (player != null) {
      player.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (_failed) {
      content = Container(
        color: AppTokens.surface,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.videoOff,
              size: AppTokens.iconLg,
              color: AppTokens.inkMuted,
            ),
            const SizedBox(height: AppTokens.space2),
            Text(
              'Video',
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          ],
        ),
      );
    } else if (_controller == null) {
      content = Container(
        color: AppTokens.surface,
        alignment: Alignment.center,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else {
      content = Video(
        controller: _controller!,
        controls: widget.showControls ? AdaptiveVideoControls : NoVideoControls,
        fit: BoxFit.contain,
        fill: AppTokens.canvas,
      );
    }
    final radius = BorderRadius.circular(
      widget.borderRadius ?? AppTokens.radiusMd,
    );
    return ClipRRect(
      borderRadius: radius,
      child: widget.height != null
          ? SizedBox(height: widget.height, child: content)
          : content,
    );
  }
}
