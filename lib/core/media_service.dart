import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Snapshot of the current media playback state.
class MediaPlaybackSnapshot {
  const MediaPlaybackSnapshot({
    this.activePath,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final String? activePath;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
}

/// Platform backend contract for audio recording, playback, and camera capture.
/// Injectable for deterministic unit and widget testing.
abstract class MediaBackend {
  Future<bool> startRecording(String outputPath);
  Future<String?> stopRecording();
  Future<String?> capturePhoto();
  Future<bool> play(String absolutePath);
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<MediaPlaybackSnapshot> pollState();
}

/// Default cross-platform media backend:
/// - Android: built-in `MediaRecorder`, `MediaPlayer`, and `ACTION_IMAGE_CAPTURE`
///   via `com.r0madeus.locus/media` MethodChannel (zero native pub bloat).
/// - Linux/Desktop: `pw-record`/`arecord`/`ffmpeg` for recording,
///   `ffplay`/`mpv`/`pw-play` for audio playback, and `file_selector` for photo.
class PlatformMediaBackend implements MediaBackend {
  static const MethodChannel _channel = MethodChannel(
    'com.r0madeus.locus/media',
  );

  Process? _recordProcess;
  String? _recordingPath;
  Process? _playProcess;
  String? _playingPath;
  DateTime? _playStartedAt;
  Duration _playBaseOffset = Duration.zero;
  Duration _probedDuration = Duration.zero;
  double _playbackSpeed = 1.0;
  bool _isPlaying = false;

  Future<Duration> _probeDuration(String path) async {
    if (!Platform.isLinux || path.startsWith('http://') || path.startsWith('https://')) {
      return Duration.zero;
    }
    try {
      final res = await Process.run('ffprobe', <String>[
        '-v',
        'error',
        '-show_entries',
        'format=duration',
        '-of',
        'default=noprint_wrappers=1:nokey=1',
        path,
      ]);
      if (res.exitCode == 0) {
        final sec = double.tryParse('${res.stdout}'.trim());
        if (sec != null && sec.isFinite && sec > 0) {
          return Duration(milliseconds: (sec * 1000).round());
        }
      }
    } catch (_) {}
    return Duration.zero;
  }

  Future<bool> _spawnLinuxPlayer(String path, Duration startOffset) async {
    final sec = (startOffset.inMilliseconds / 1000.0).toStringAsFixed(2);
    final speedStr = _playbackSpeed.toStringAsFixed(2);
    final cmds = <List<String>>[
      <String>[
        'mpv',
        '--no-video',
        '--really-quiet',
        if (startOffset > Duration.zero) '--start=$sec',
        if (_playbackSpeed != 1.0) '--speed=$speedStr',
        path,
      ],
      <String>[
        'ffplay',
        '-nodisp',
        '-autoexit',
        if (startOffset > Duration.zero) ...['-ss', sec],
        '-loglevel',
        'quiet',
        path,
      ],
      if (startOffset == Duration.zero &&
          !path.startsWith('http://') &&
          !path.startsWith('https://'))
        <String>['pw-play', path],
    ];
    for (final cmd in cmds) {
      try {
        final proc = await Process.start(cmd.first, cmd.sublist(1));
        _playProcess = proc;
        _playingPath = path;
        _playStartedAt = DateTime.now();
        _playBaseOffset = startOffset;
        _isPlaying = true;
        unawaited(
          proc.exitCode.then((_) {
            if (identical(_playProcess, proc)) {
              _isPlaying = false;
              _playProcess = null;
              _playStartedAt = null;
            }
          }),
        );
        return true;
      } catch (_) {}
    }
    return false;
  }

  void setPlaybackSpeed(double speed) {
    _playbackSpeed = speed.clamp(0.5, 2.5);
    if (_isPlaying && _playingPath != null && Platform.isLinux) {
      final currentPos = _playStartedAt != null
          ? _playBaseOffset +
                Duration(
                  milliseconds:
                      (DateTime.now().difference(_playStartedAt!).inMilliseconds *
                              _playbackSpeed)
                          .round(),
                )
          : _playBaseOffset;
      _playProcess?.kill();
      _playProcess = null;
      unawaited(_spawnLinuxPlayer(_playingPath!, currentPos));
    }
  }

  @override
  Future<bool> startRecording(String outputPath) async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'startRecording',
          <String, dynamic>{'path': outputPath},
        );
        if (ok == true) {
          _recordingPath = outputPath;
          return true;
        }
      } catch (_) {}
      return false;
    }

    if (Platform.isLinux) {
      await stopRecording();
      final wavPath = outputPath.endsWith('.m4a')
          ? '${outputPath.substring(0, outputPath.length - 4)}.wav'
          : outputPath;
      for (final cmd in <List<String>>[
        <String>['pw-record', wavPath],
        <String>['arecord', '-f', 'cd', '-t', 'wav', wavPath],
        <String>['ffmpeg', '-y', '-f', 'pulse', '-i', 'default', outputPath],
      ]) {
        try {
          _recordProcess = await Process.start(cmd.first, cmd.sublist(1));
          _recordingPath = cmd.first == 'ffmpeg' ? outputPath : wavPath;
          return true;
        } catch (_) {}
      }
    }
    return false;
  }

  @override
  Future<String?> stopRecording() async {
    if (Platform.isAndroid) {
      try {
        final path = await _channel.invokeMethod<String>('stopRecording');
        _recordingPath = null;
        return path;
      } catch (_) {
        _recordingPath = null;
        return null;
      }
    }

    final proc = _recordProcess;
    final path = _recordingPath;
    _recordProcess = null;
    _recordingPath = null;
    if (proc != null) {
      proc.kill(ProcessSignal.sigint);
      try {
        await proc.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        proc.kill(ProcessSignal.sigkill);
      }
    }
    if (path != null && File(path).existsSync()) {
      return path;
    }
    return null;
  }

  @override
  Future<String?> capturePhoto() async {
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<String>('capturePhoto');
      } catch (_) {
        return null;
      }
    }
    const imageGroup = XTypeGroup(
      label: 'Images',
      extensions: <String>['jpg', 'jpeg', 'png', 'webp'],
    );
    final picked = await openFile(acceptedTypeGroups: const [imageGroup]);
    return picked?.path;
  }

  @override
  Future<bool> play(String absolutePath) async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'play',
          <String, dynamic>{'path': absolutePath},
        );
        if (ok == true) {
          _playingPath = absolutePath;
          _isPlaying = true;
          return true;
        }
      } catch (_) {}
      return false;
    }

    final sameTrack = _playingPath == absolutePath;
    final resumeOffset = sameTrack ? _playBaseOffset : Duration.zero;
    _playProcess?.kill();
    _playProcess = null;
    _isPlaying = false;
    _playStartedAt = null;

    final isUrl =
        absolutePath.startsWith('http://') ||
        absolutePath.startsWith('https://');
    if (!isUrl && !File(absolutePath).existsSync()) return false;
    if (!sameTrack) {
      _probedDuration = Duration.zero;
      unawaited(
        _probeDuration(absolutePath).then((d) {
          if (_playingPath == absolutePath) _probedDuration = d;
        }),
      );
    }
    if (Platform.isLinux) {
      return _spawnLinuxPlayer(absolutePath, resumeOffset);
    }
    return false;
  }

  @override
  Future<void> pause() async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('pause');
      } catch (_) {}
      _isPlaying = false;
      return;
    }
    if (_playStartedAt != null) {
      _playBaseOffset += Duration(
        milliseconds:
            (DateTime.now().difference(_playStartedAt!).inMilliseconds *
                    _playbackSpeed)
                .round(),
      );
      _playStartedAt = null;
    }
    _playProcess?.kill();
    _playProcess = null;
    _isPlaying = false;
  }

  @override
  Future<void> seek(Duration position) async {
    final clamped = position.isNegative ? Duration.zero : position;
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>(
          'seek',
          <String, dynamic>{'ms': clamped.inMilliseconds},
        );
      } catch (_) {}
      return;
    }
    _playBaseOffset = clamped;
    if (_isPlaying && _playingPath != null && Platform.isLinux) {
      final path = _playingPath!;
      _playProcess?.kill();
      _playProcess = null;
      await _spawnLinuxPlayer(path, clamped);
    }
  }

  @override
  Future<void> stop() async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('stop');
      } catch (_) {}
    } else {
      _playProcess?.kill();
      _playProcess = null;
    }
    _isPlaying = false;
    _playingPath = null;
    _playStartedAt = null;
    _playBaseOffset = Duration.zero;
    _probedDuration = Duration.zero;
  }

  @override
  Future<MediaPlaybackSnapshot> pollState() async {
    if (Platform.isAndroid) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>('getState');
        if (raw != null) {
          return MediaPlaybackSnapshot(
            activePath: raw['path'] as String? ?? _playingPath,
            isPlaying: raw['isPlaying'] == true,
            position: Duration(milliseconds: (raw['positionMs'] as int?) ?? 0),
            duration: Duration(milliseconds: (raw['durationMs'] as int?) ?? 0),
          );
        }
      } catch (_) {}
    }
    final elapsed = _isPlaying && _playStartedAt != null
        ? _playBaseOffset +
              Duration(
                milliseconds:
                    (DateTime.now().difference(_playStartedAt!).inMilliseconds *
                            _playbackSpeed)
                        .round(),
              )
        : _playBaseOffset;
    return MediaPlaybackSnapshot(
      activePath: _playingPath,
      isPlaying: _isPlaying,
      position: elapsed,
      duration: _probedDuration,
    );
  }
}

/// Shared media playback, voice recording, camera capture, and timestamp
/// service for Locus modules and QuickJS plugins (`locus.media`).
class MediaService extends ChangeNotifier {
  MediaService({MediaBackend? backend})
    : _backend = backend ?? PlatformMediaBackend();

  static final MediaService instance = MediaService();

  MediaBackend _backend;
  Timer? _pollTimer;

  String? _activeAbsolutePath;
  String? _activeRelativePath;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool _isRecording = false;
  DateTime? _recordStartedAt;
  Timer? _recordTimer;

  double _playbackSpeed = 1.0;

  String? get activeAbsolutePath => _activeAbsolutePath;
  String? get activeRelativePath => _activeRelativePath;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
  double get playbackSpeed => _playbackSpeed;

  void setPlaybackSpeed(double speed) {
    _playbackSpeed = speed.clamp(0.5, 2.5);
    final backend = _backend;
    if (backend is PlatformMediaBackend) {
      backend.setPlaybackSpeed(_playbackSpeed);
    }
    notifyListeners();
  }
  bool get isRecording => _isRecording;
  Duration get recordingElapsed =>
      _isRecording && _recordStartedAt != null
      ? DateTime.now().difference(_recordStartedAt!)
      : Duration.zero;

  /// Replaces the active backend (used in unit/widget tests).
  void setBackendForTesting(MediaBackend backend) {
    _backend = backend;
  }

  /// Formats a [Duration] as `mm:ss` or `hh:mm:ss`.
  static String formatTimestamp(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final hours = total ~/ 3600;
    final mins = (total % 3600) ~/ 60;
    final secs = total % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    if (hours > 0) return '$hours:${two(mins)}:${two(secs)}';
    return '${two(mins)}:${two(secs)}';
  }

  /// Parses `mm:ss` or `hh:mm:ss` (with optional brackets) to total seconds.
  static int? parseTimestampSeconds(String raw) {
    final cleaned = raw.trim().replaceAll('[', '').replaceAll(']', '');
    final parts = cleaned.split(':');
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]);
      final s = int.tryParse(parts[1]);
      if (m != null && s != null && m >= 0 && s >= 0 && s < 60) {
        return m * 60 + s;
      }
    } else if (parts.length == 3) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final s = int.tryParse(parts[2]);
      if (h != null && m != null && s != null && h >= 0 && m >= 0 && s >= 0) {
        return h * 3600 + m * 60 + s;
      }
    }
    return null;
  }

  Future<bool> playFile(String absolutePath, {String? relativePath}) async {
    final ok = await _backend.play(absolutePath);
    _activeAbsolutePath = absolutePath;
    _activeRelativePath = relativePath ?? p.basename(absolutePath);
    _isPlaying = ok;
    if (ok) {
      _startPolling();
    }
    notifyListeners();
    return ok;
  }

  Future<void> pause() async {
    await _backend.pause();
    _isPlaying = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    notifyListeners();
  }

  Future<void> togglePlayPause(
    String absolutePath, {
    String? relativePath,
  }) async {
    if (_isPlaying && _activeAbsolutePath == absolutePath) {
      await pause();
    } else {
      await playFile(absolutePath, relativePath: relativePath);
    }
  }

  Future<void> seek(Duration target) async {
    final clamped = target < Duration.zero ? Duration.zero : target;
    _position = clamped;
    await _backend.seek(clamped);
    notifyListeners();
  }

  Future<void> stop() async {
    await _backend.stop();
    _pollTimer?.cancel();
    _pollTimer = null;
    _isPlaying = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _activeAbsolutePath = null;
    _activeRelativePath = null;
    notifyListeners();
  }

  Future<bool> startVoiceRecording(String vaultRoot) async {
    if (vaultRoot.isEmpty) return false;
    final attachDir = Directory(p.join(vaultRoot, 'attachments'))
      ..createSync(recursive: true);
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final outPath = p.join(attachDir.path, 'rec_$stamp.m4a');
    final ok = await _backend.startRecording(outPath);
    if (!ok) return false;
    _isRecording = true;
    _recordStartedAt = DateTime.now();
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => notifyListeners(),
    );
    notifyListeners();
    return true;
  }

  /// Stops active recording and returns the vault-relative path
  /// (`attachments/rec_...`) if a file was produced.
  Future<String?> stopVoiceRecording(String vaultRoot) async {
    _recordTimer?.cancel();
    _recordTimer = null;
    _isRecording = false;
    _recordStartedAt = null;
    final produced = await _backend.stopRecording();
    notifyListeners();
    if (produced == null || produced.isEmpty) return null;
    if (vaultRoot.isNotEmpty && p.isWithin(vaultRoot, produced)) {
      return p.relative(produced, from: vaultRoot).replaceAll('\\', '/');
    }
    return produced;
  }

  Future<String?> captureCameraPhoto() => _backend.capturePhoto();

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      final snap = await _backend.pollState();
      _isPlaying = snap.isPlaying;
      _position = snap.position;
      if (snap.duration > Duration.zero) {
        _duration = snap.duration;
      }
      if (!snap.isPlaying) {
        _pollTimer?.cancel();
        _pollTimer = null;
      }
      notifyListeners();
    });
  }
}
