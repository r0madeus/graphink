import 'dart:async';

import 'package:flutter/services.dart';

/// Handles `locus://` deep links from command-line arguments and native
/// platform channels (Linux single-instance forwarding, Android intents).
abstract final class DeepLinkService {
  static const MethodChannel _channel = MethodChannel(
    'com.r0madeus.locus/deep_link',
  );
  static final StreamController<Uri> _controller =
      StreamController<Uri>.broadcast();
  static final List<Uri> _pending = <Uri>[];
  static bool _channelReady = false;

  /// Platform events (new URI received while the app is running).
  static Stream<Uri> get stream => _controller.stream;

  static bool isSupportedScheme(String scheme) {
    final lower = scheme.toLowerCase();
    return lower == 'locus' || lower == 'graphink';
  }

  /// Parses a raw `locus://...` (or legacy `graphink://...`) string.
  /// Returns null for non-links.
  static Uri? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    if (!lower.startsWith('locus://') && !lower.startsWith('graphink://')) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !isSupportedScheme(uri.scheme)) return null;
    if (uri.host.isEmpty) return null;
    return uri;
  }

  /// Called once from `main` with process arguments. Also asks the native
  /// side for pending URIs (initial Android intent / Linux GApplication open).
  static Future<void> initialize(List<String> args) async {
    for (final arg in args) {
      _enqueue(arg);
    }
    if (_channelReady) return;
    _channelReady = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onUri' && call.arguments is String) {
        _enqueue(call.arguments as String);
      }
      return null;
    });
    try {
      final pending = await _channel.invokeMethod<List<dynamic>>(
        'getPendingUris',
      );
      if (pending != null) {
        for (final item in pending) {
          if (item is String) _enqueue(item);
        }
      }
    } catch (_) {
      // Platform channel is unavailable on unsupported platforms/tests.
    }
  }

  static void _enqueue(String raw) {
    final uri = parse(raw);
    if (uri == null) return;
    if (_controller.hasListener) {
      _controller.add(uri);
    } else {
      _pending.add(uri);
    }
  }

  /// URIs received before any listener attached; cleared after reading.
  static List<Uri> takePending() {
    final copy = List<Uri>.of(_pending);
    _pending.clear();
    return copy;
  }

  /// Test helper to simulate an incoming deep link.
  static void enqueueForTesting(Uri uri) {
    _pending.add(uri);
    _controller.add(uri);
  }
}
