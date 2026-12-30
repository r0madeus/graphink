import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../theme/locus_palette.dart';

/// Edges used by the frameless desktop window for native resize drags.
enum WindowResizeEdge {
  left,
  right,
  top,
  bottom,
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
}

/// Syncs native window chrome (title bar, status/navigation bars) with the
/// active Locus theme on Linux (GTK header bar), Windows (DWM) and Android.
///
/// On Linux and Windows Locus draws its own Obsidian-style unified top bar,
/// so these helpers also move, resize, minimize, maximize and close the native
/// window through the same `window_chrome` channel.
class PlatformWindowChrome {
  PlatformWindowChrome._();

  static const MethodChannel channel = MethodChannel(
    'com.r0madeus.locus/window_chrome',
  );

  static String? _lastKey;

  /// Whether the current desktop runner draws a custom unified title bar.
  static bool get usesCustomTitleBar {
    if (kIsWeb) return false;
    return Platform.isLinux || Platform.isWindows;
  }

  /// Payload sent to the desktop runners. Colors are 0xRRGGBB integers.
  static Map<String, Object> payloadFor(LocusPalette palette) => {
    'dark': palette.brightness == Brightness.dark,
    'surface': _rgb(palette.surface),
    'ink': _rgb(palette.inkPrimary),
    'border': _rgb(palette.border),
  };

  /// Android system bar style (transparent, edge-to-edge, readable icons).
  static SystemUiOverlayStyle overlayStyleFor(LocusPalette palette) {
    final dark = palette.brightness == Brightness.dark;
    final icons = dark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      statusBarIconBrightness: icons,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    );
  }

  /// Applies [palette] to the native chrome; cheap when nothing changed.
  static Future<void> apply(LocusPalette palette) async {
    if (kIsWeb) return;
    final payload = payloadFor(palette);
    final key = payload.toString();
    if (key == _lastKey) return;
    _lastKey = key;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        SystemChrome.setSystemUIOverlayStyle(overlayStyleFor(palette));
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        try {
          await channel.invokeMethod<void>('setChrome', payload);
        } on MissingPluginException {
          // Runner without the bridge (tests, older builds) or not ready yet;
          // forget the cache so the next theme rebuild retries.
          _lastKey = null;
        } on PlatformException {
          // Native side rejected the update; chrome stays as-is.
        }
      default:
        break;
    }
  }

  /// Starts a native window move drag from the custom title bar.
  static Future<void> startDrag() => _invoke('startDrag');

  /// Starts a native window resize drag from a frameless edge/corner.
  static Future<void> startResize(WindowResizeEdge edge) =>
      _invoke('startResize', {'edge': edge.name});

  static Future<void> minimize() => _invoke('minimize');

  static Future<void> toggleMaximize() => _invoke('toggleMaximize');

  static Future<void> close() => _invoke('close');

  static Future<bool> isMaximized() async {
    try {
      final result = await channel.invokeMethod<bool>('isMaximized');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Native bridge unavailable (tests, older builds).
    } on PlatformException {
      // Native side rejected the request; leave window chrome unchanged.
    }
  }

  @visibleForTesting
  static void resetCache() => _lastKey = null;

  static int _rgb(Color c) => c.toARGB32() & 0xFFFFFF;
}
