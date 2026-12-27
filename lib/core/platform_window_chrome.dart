import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../theme/graphink_palette.dart';

/// Syncs native window chrome (title bar, status/navigation bars) with the
/// active Graphink theme on Linux (GTK header bar), Windows (DWM) and Android.
class PlatformWindowChrome {
  PlatformWindowChrome._();

  static const MethodChannel channel = MethodChannel(
    'com.r0madeus.graphink/window_chrome',
  );

  static String? _lastKey;

  /// Payload sent to the desktop runners. Colors are 0xRRGGBB integers.
  static Map<String, Object> payloadFor(GraphinkPalette palette) => {
    'dark': palette.brightness == Brightness.dark,
    'surface': _rgb(palette.surface),
    'ink': _rgb(palette.inkPrimary),
    'border': _rgb(palette.border),
  };

  /// Android system bar style (transparent, edge-to-edge, readable icons).
  static SystemUiOverlayStyle overlayStyleFor(GraphinkPalette palette) {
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
  static Future<void> apply(GraphinkPalette palette) async {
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

  @visibleForTesting
  static void resetCache() => _lastKey = null;

  static int _rgb(Color c) => c.toARGB32() & 0xFFFFFF;
}
