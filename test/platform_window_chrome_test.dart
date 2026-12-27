import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/platform_window_chrome.dart';
import 'package:graphink/theme/graphink_palette.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    PlatformWindowChrome.resetCache();
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformWindowChrome.channel, null);
  });

  test('payload reflects brightness and colors', () {
    final dark = PlatformWindowChrome.payloadFor(GraphinkPalette.neomodernDark);
    final light = PlatformWindowChrome.payloadFor(GraphinkPalette.paperLight);
    expect(dark['dark'], isTrue);
    expect(light['dark'], isFalse);
    expect(
      dark['surface'],
      GraphinkPalette.neomodernDark.surface.toARGB32() & 0xFFFFFF,
    );
    expect(
      light['ink'],
      GraphinkPalette.paperLight.inkPrimary.toARGB32() & 0xFFFFFF,
    );
  });

  test('overlay style uses opposite icon brightness and transparent bars', () {
    final dark = PlatformWindowChrome.overlayStyleFor(
      GraphinkPalette.neomodernDark,
    );
    final light = PlatformWindowChrome.overlayStyleFor(
      GraphinkPalette.paperLight,
    );
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(dark.systemNavigationBarColor, const Color(0x00000000));
    expect(dark.systemNavigationBarContrastEnforced, isFalse);
  });

  test('linux sends setChrome once per palette change', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformWindowChrome.channel, (call) async {
          calls.add(call);
          return null;
        });
    await PlatformWindowChrome.apply(GraphinkPalette.paperLight);
    await PlatformWindowChrome.apply(GraphinkPalette.paperLight);
    await PlatformWindowChrome.apply(GraphinkPalette.neomodernDark);
    expect(calls.map((c) => c.method), ['setChrome', 'setChrome']);
    expect((calls.first.arguments as Map)['dark'], isFalse);
    expect((calls.last.arguments as Map)['dark'], isTrue);
  });

  test('missing native bridge does not throw', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await PlatformWindowChrome.apply(GraphinkPalette.paperLight);
  });
}
