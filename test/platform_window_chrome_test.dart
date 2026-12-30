import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/platform_window_chrome.dart';
import 'package:locus/theme/locus_palette.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    PlatformWindowChrome.resetCache();
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformWindowChrome.channel, null);
  });

  test('payload reflects brightness and colors', () {
    final dark = PlatformWindowChrome.payloadFor(LocusPalette.neomodernDark);
    final light = PlatformWindowChrome.payloadFor(LocusPalette.paperLight);
    expect(dark['dark'], isTrue);
    expect(light['dark'], isFalse);
    expect(
      dark['surface'],
      LocusPalette.neomodernDark.surface.toARGB32() & 0xFFFFFF,
    );
    expect(
      light['ink'],
      LocusPalette.paperLight.inkPrimary.toARGB32() & 0xFFFFFF,
    );
  });

  test('overlay style uses opposite icon brightness and transparent bars', () {
    final dark = PlatformWindowChrome.overlayStyleFor(
      LocusPalette.neomodernDark,
    );
    final light = PlatformWindowChrome.overlayStyleFor(LocusPalette.paperLight);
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
    await PlatformWindowChrome.apply(LocusPalette.paperLight);
    await PlatformWindowChrome.apply(LocusPalette.paperLight);
    await PlatformWindowChrome.apply(LocusPalette.neomodernDark);
    expect(calls.map((c) => c.method), ['setChrome', 'setChrome']);
    expect((calls.first.arguments as Map)['dark'], isFalse);
    expect((calls.last.arguments as Map)['dark'], isTrue);
  });

  test('missing native bridge does not throw', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await PlatformWindowChrome.apply(LocusPalette.paperLight);
  });

  test('frameless title-bar commands call the native channel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformWindowChrome.channel, (call) async {
          calls.add(call);
          if (call.method == 'isMaximized') return true;
          return null;
        });
    await PlatformWindowChrome.startDrag();
    await PlatformWindowChrome.startResize(WindowResizeEdge.topLeft);
    await PlatformWindowChrome.minimize();
    await PlatformWindowChrome.toggleMaximize();
    await PlatformWindowChrome.close();
    expect(await PlatformWindowChrome.isMaximized(), isTrue);
    expect(calls.map((c) => c.method), [
      'startDrag',
      'startResize',
      'minimize',
      'toggleMaximize',
      'close',
      'isMaximized',
    ]);
    expect((calls[1].arguments as Map)['edge'], 'topLeft');
  });

  test('usesCustomTitleBar is true on desktop Linux/Windows hosts', () {
    // Tests run on a Linux host; Android/tablet layouts never show window keys.
    expect(PlatformWindowChrome.usesCustomTitleBar, isTrue);
    expect(WindowResizeEdge.values.map((e) => e.name), contains('bottomRight'));
  });
}
