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
///   via `com.r0madeus.graphink/media` MethodChannel (zero native pub bloat).
/// - Linux/Desktop: `pw-record`/`arecord`/`ffmpeg` for recording,
///   `ffplay`/`mpv`/`pw-play` for audio playback, and `file_selector` for photo.
class PlatformMediaBackend implements MediaBackend {
  static const MethodChannel _channel = MethodChannel(
    'com.r0madeus.graphink/media',
  );

  Process? _recordProcess;
  String? _recordingPath;
  Process? _playProcess;
  String? _playingPath;
  DateTime? _playStartedAt;
  Duration _playBaseOffset = Duration.zero;
  bool _isPlaying = false;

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

    await stop();
    if (!File(absolutePath).existsSync()) return false;
    if (Platform.isLinux) {
      for (final cmd in <List<String>>[
        <String>['mpv', '--no-video', '--really-quiet', absolutePath],
        <String>['ffplay', '-nodisp', '-autoexit', '-loglevel', 'quiet', absolutePath],
        <String>['pw-play', absolutePath],
      ]) {
        try {
          _playProcess = await Process.start(cmd.first, cmd.sublist(1));
          _playingPath = absolutePath;
          _playStartedAt = DateTime.now();
          _playBaseOffset = Duration.zero;
          _isPlaying = true;
          unawaited(
            _playProcess!.exitCode.then((_) {
              _isPlaying = false;
              _playProcess = null;
            }),
          );
          return true;
        } catch (_) {}
      }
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
      _playBaseOffset += DateTime.now().difference(_playStartedAt!);
      _playStartedAt = null;
    }
    _playProcess?.kill();
    _playProcess = null;
    _isPlaying = false;
  }

  @override
  Future<void> seek(Duration position) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>(
          'seek',
          <String, dynamic>{'ms': position.inMilliseconds},
        );
      } catch (_) {}
      return;
    }
    _playBaseOffset = position;
    if (_isPlaying && _playingPath != null && Platform.isLinux) {
      final path = _playingPath!;
      _playProcess?.kill();
      _playProcess = null;
      final sec = (position.inMilliseconds / 1000.0).toStringAsFixed(2);
      for (final cmd in <List<String>>[
        <String>['mpv', '--no-video', '--really-quiet', '--start=$sec', path],
        <String>['ffplay', '-nodisp', '-autoexit', '-ss', sec, '-loglevel', 'quiet', path],
      ]) {
        try {
          _playProcess = await Process.start(cmd.first, cmd.sublist(1));
          _playStartedAt = DateTime.now();
          return;
        } catch (_) {}
      }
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
        ? _playBaseOffset + DateTime.now().difference(_playStartedAt!)
        : _playBaseOffset;
    return MediaPlaybackSnapshot(
      activePath: _playingPath,
      isPlaying: _isPlaying,
      position: elapsed,
      duration: Duration.zero,
    );
  }
}

/// Shared media playback, voice recording, camera capture, and timestamp
/// service for Graphink modules and QuickJS plugins (`graphink.media`).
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

  String? get activeAbsolutePath => _activeAbsolutePath;
  String? get activeRelativePath => _activeRelativePath;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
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
