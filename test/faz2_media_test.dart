import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/file_viewer_registry.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/media_service.dart';
import 'package:graphink/core/module.dart';
import 'package:graphink/l10n/app_localizations.dart';
import 'package:graphink/modules/builtin_modules.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/ui/media_player_view.dart';
import 'package:graphink/ui/note_drawer.dart';
import 'package:graphink/ui/pdf_viewer_view.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

class _FakeMediaBackend implements MediaBackend {
  String? lastPlayedPath;
  Duration lastSeek = Duration.zero;
  bool playing = false;
  String? recordingPath;
  String? fakePhotoPath;

  @override
  Future<bool> startRecording(String outputPath) async {
    recordingPath = outputPath;
    File(outputPath)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(<int>[1, 2, 3, 4]);
    return true;
  }

  @override
  Future<String?> stopRecording() async {
    final out = recordingPath;
    recordingPath = null;
    return out;
  }

  @override
  Future<String?> capturePhoto() async => fakePhotoPath;

  @override
  Future<bool> play(String absolutePath) async {
    lastPlayedPath = absolutePath;
    playing = true;
    return true;
  }

  @override
  Future<void> pause() async {
    playing = false;
  }

  @override
  Future<void> seek(Duration position) async {
    lastSeek = position;
  }

  @override
  Future<void> stop() async {
    playing = false;
    lastPlayedPath = null;
  }

  @override
  Future<MediaPlaybackSnapshot> pollState() async => MediaPlaybackSnapshot(
    activePath: lastPlayedPath,
    isPlaying: playing,
    position: lastSeek,
    duration: const Duration(minutes: 5),
  );
}

void main() {
  late _FakeMediaBackend fakeBackend;

  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
    registerBuiltInFileViewers();
  });

  setUp(() {
    fakeBackend = _FakeMediaBackend();
    MediaService.instance.setBackendForTesting(fakeBackend);
  });

  tearDown(() async {
    await MediaService.instance.stop();
  });

  test('MediaService timestamps, voice recording, camera & FileViewerRegistry', () async {
    expect(MediaService.formatTimestamp(const Duration(seconds: 252)), '04:12');
    expect(
      MediaService.formatTimestamp(const Duration(seconds: 3852)),
      '1:04:12',
    );
    expect(MediaService.parseTimestampSeconds('[04:12]'), 252);
    expect(MediaService.parseTimestampSeconds('1:04:12'), 3852);
    expect(MediaPlayerView.parseTimeFragment('t=125'), 125);
    expect(MediaPlayerView.parseTimeFragment('02:05'), 125);

    expect(FileViewerRegistry.instance.canOpen('attachments/rec.m4a'), isTrue);
    expect(FileViewerRegistry.instance.canOpen('media/track.mp3#t=30'), isTrue);
    expect(FileViewerRegistry.instance.canOpen('videos/demo.mp4'), isTrue);

    final dir = Directory.systemTemp.createTempSync('graphink_media_');
    addTearDown(() => dir.deleteSync(recursive: true));

    final started = await MediaService.instance.startVoiceRecording(dir.path);
    expect(started, isTrue);
    expect(MediaService.instance.isRecording, isTrue);

    final rel = await MediaService.instance.stopVoiceRecording(dir.path);
    expect(rel, isNotNull);
    expect(rel!, startsWith('attachments/rec_'));
    expect(File(p.join(dir.path, rel)).existsSync(), isTrue);
  });

  testWidgets(
    'NoteDrawer renders InlineMediaPlayerCard and clickable [02:05] timestamp seeks MediaService',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('graphink_media_ui_');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory(p.join(dir.path, 'attachments')).createSync(recursive: true);
      File(p.join(dir.path, 'attachments', 'lecture.m4a'))
          .writeAsBytesSync(<int>[1, 2, 3, 4]);
      File(p.join(dir.path, 'Lecture.md')).writeAsStringSync(
        '# Lecture\n\n![[attachments/lecture.m4a]]\n\n[02:05]\n',
      );

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, '.prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() async {
        await controller.openVaultDirectory(dir.path);
        await controller.openNoteByPath('Lecture.md', openDrawer: true);
        controller.setEditing(false);
      });

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: NoteDrawer(controller: controller, width: 640),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(InlineMediaPlayerCard), findsOneWidget);
      expect(find.text('lecture.m4a'), findsOneWidget);

      await tester.tap(find.byTooltip('Play'));
      await tester.pumpAndSettle();
      expect(fakeBackend.playing, isTrue);
      expect(fakeBackend.lastPlayedPath, endsWith('lecture.m4a'));

      await tester.tap(find.text('02:05', findRichText: true));
      await tester.pumpAndSettle();
      expect(fakeBackend.lastSeek, const Duration(seconds: 125));
      await MediaService.instance.stop();
    },
  );

  test(
    'QuickJS API v2.1: plugin with media & capture permissions emits media_action and capture_action events',
    () async {
      final dir = Directory.systemTemp.createTempSync('graphink_plugin_media_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final pluginDir = Directory(
        p.join(dir.path, '.graphink', 'plugins', 'focus-audio'),
      )..createSync(recursive: true);
      File(p.join(pluginDir.path, 'graphink-plugin.json')).writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'id': 'focus-audio',
          'name': 'Focus Audio',
          'version': '2.1.0',
          'apiVersion': 2,
          'main': 'main.js',
          'permissions': <String>['media', 'capture', 'commands'],
        }),
      );
      File(p.join(pluginDir.path, 'main.js')).writeAsStringSync('''
        graphink.media.play("attachments/ambient.mp3");
        graphink.media.seek(42);
        graphink.capture.audio();
      ''');

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, '.prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await controller.openVaultDirectory(dir.path);
      await controller.setPluginEnabled(
        'focus-audio',
        true,
        permissions: const <String>['media', 'capture', 'commands'],
      );

      final events = await controller.pluginDrainEvents();
      expect(
        events.any(
          (e) =>
              e.kind == 'media_action' &&
              e.message == 'play' &&
              e.payloadJson.contains('ambient.mp3'),
        ),
        isTrue,
      );
      expect(
        events.any(
          (e) =>
              e.kind == 'media_action' &&
              e.message == 'seek' &&
              e.payloadJson.contains('42'),
        ),
        isTrue,
      );
      expect(
        events.any(
          (e) => e.kind == 'capture_action' && e.message == 'audio',
        ),
        isTrue,
      );
    },
  );

  test(
    'Modularity: quick-notes, pdf-viewer, media and camera toggle cleanly via ModuleRegistry',
    () async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      final registry = ModuleRegistry();
      final actions = ModuleShellActions(
        newNoteDialog: () async {},
        pickVaultFolder: () async {},
        checkForUpdates: () async {},
        openQuickNotes: () {},
      );
      await registry.load(buildBuiltInModules(controller, actions));

      expect(registry.isEnabled('quick-notes'), isTrue);
      expect(registry.isEnabled('pdf-viewer'), isTrue);
      expect(registry.isEnabled('media'), isTrue);
      expect(registry.isEnabled('camera'), isTrue);
      expect(FileViewerRegistry.instance.canOpen('doc.pdf'), isTrue);
      expect(
        FileViewerRegistry.instance.inlineViewerForPath('rec.m4a'),
        isNotNull,
      );
      expect(
        registry.editorToolbarItems.any((i) => i.id == 'module.media.voiceRecord'),
        isTrue,
      );
      expect(
        registry.editorToolbarItems.any((i) => i.id == 'module.camera.capture'),
        isTrue,
      );
      expect(
        registry.ribbonActions.any((a) => a.id == 'module.quickNotes'),
        isTrue,
      );

      // Disabling each module must cleanly remove its viewer/toolbar/ribbon contributions.
      await registry.setEnabled('pdf-viewer', false);
      expect(FileViewerRegistry.instance.canOpen('doc.pdf'), isFalse);

      await registry.setEnabled('media', false);
      expect(
        FileViewerRegistry.instance.inlineViewerForPath('rec.m4a'),
        isNull,
      );
      expect(
        registry.editorToolbarItems.any((i) => i.id == 'module.media.voiceRecord'),
        isFalse,
      );

      await registry.setEnabled('camera', false);
      expect(
        registry.editorToolbarItems.any((i) => i.id == 'module.camera.capture'),
        isFalse,
      );

      await registry.setEnabled('quick-notes', false);
      expect(
        registry.ribbonActions.any((a) => a.id == 'module.quickNotes'),
        isFalse,
      );

      // Re-enabling restores them cleanly.
      await registry.setEnabled('pdf-viewer', true);
      await registry.setEnabled('media', true);
      expect(FileViewerRegistry.instance.canOpen('doc.pdf'), isTrue);
      expect(
        FileViewerRegistry.instance.inlineViewerForPath('rec.m4a'),
        isNotNull,
      );
    },
  );
}
