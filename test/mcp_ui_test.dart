import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/mcp_service.dart';
import 'package:locus/core/module.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/mcp_settings_section.dart';
import 'package:locus/ui/settings_screen.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('AI access settings section renders with master switch off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = WorkspaceController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: McpSettingsSection(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('AI access'), findsOneWidget);
    expect(find.text('Enable AI access (MCP)'), findsOneWidget);
    expect(find.text('Approved clients'), findsOneWidget);
    expect(find.text('No AI clients approved yet.'), findsOneWidget);
    expect(find.text('Bridge stopped'), findsOneWidget);
    expect(find.text('Pending edit proposals'), findsOneWidget);

    // Disposing the section cancels its polling timer cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('Flatpak shim command uses flatpak run and quotes vault paths', () {
    expect(
      buildFlatpakMcpShimCommand(
        appId: 'io.github.r0madeus.Locus',
        vaultPath: '/home/user/Vault',
      ),
      'flatpak run --command=locus-mcp io.github.r0madeus.Locus --vault /home/user/Vault',
    );
    expect(
      buildFlatpakMcpShimCommand(
        appId: 'io.github.r0madeus.Locus',
        vaultPath: "/home/user/My Vault's Notes",
      ),
      "flatpak run --command=locus-mcp io.github.r0madeus.Locus --vault '/home/user/My Vault'\\''s Notes'",
    );
  });

  test('MCP bridge is disabled on Android platform', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(isMcpSupportedPlatform, isFalse);
    await McpService.instance.attach('android-vault');
    expect(McpService.instance.vaultId, isNull);
  });

  testWidgets('Settings hides AI access on Android', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    final registry = ModuleRegistry();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SettingsOverlay(
            controller: controller,
            registry: registry,
            onClose: () {},
            onOpenVault: () async {},
            onReloadVault: () async {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('AI access'), findsNothing);
  });
}
