import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/vault/note_editor_ops.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:graphink/vault/vault_scanner.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test('frontmatter property set/remove preserves body and other keys', () {
    const raw = '---\ntitle: Not\ntags: [a, b]\n---\n# Not\n\n[[Bağlantı]]\n';
    final set = NoteEditorOps.setFrontmatterProperty(
      rawContent: raw,
      key: 'status',
      value: 'taslak',
    );
    expect(set, contains('status: "taslak"'));
    expect(set, contains('tags: [a, b]'));
    expect(set, endsWith('# Not\n\n[[Bağlantı]]\n'));

    final replaced = NoteEditorOps.setFrontmatterProperty(
      rawContent: raw,
      key: 'tags',
      value: <String>['hukuk', 'anayasa'],
    );
    expect(replaced, contains('tags: ["hukuk", "anayasa"]'));
    expect(replaced, isNot(contains('a, b')));

    final removed = NoteEditorOps.removeFrontmatterProperty(
      rawContent: raw,
      key: 'title',
    );
    expect(removed, isNot(contains('title: Not')));
    expect(removed, contains('tags: [a, b]'));

    final noFm = NoteEditorOps.setFrontmatterProperty(
      rawContent: '# Body\n',
      key: 'title',
      value: 'Başlık',
    );
    expect(noFm, startsWith('---\ntitle: "Başlık"\n---\n# Body'));
  });

  test('WorkspaceController file operations, tabs, bookmarks, history and conflict', () async {
    final tempDir = await Directory.systemTemp.createTemp('graphink_m3_');
    addTearDown(() => tempDir.delete(recursive: true));
    final prefs = VaultPreferences(
      fileOverride: File(p.join(tempDir.path, 'prefs.json')),
    );
    final notePath = p.join(tempDir.path, 'Hukuk', 'Anayasa.md');
    await Directory(p.join(tempDir.path, 'Hukuk')).create();
    await File(notePath).writeAsString('''---
title: Anayasa
tags: [hukuk]
---
# Anayasa

İlk sürüm.
''');
    await Directory(p.join(tempDir.path, 'Templates')).create();
    await File(p.join(tempDir.path, 'Templates', 'Temel.md'))
        .writeAsString('# {{title}}\n\nTarih: {{date}}\n');

    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(tempDir.path);
    expect(controller.snapshot.notes.length, 2);

    // Selecting opens a workspace tab; bookmark persists in .graphink.
    final id = controller.graph.findNodeByQuery('Anayasa')!;
    controller.selectNode(id);
    expect(
      controller.workspaceLayout.firstLeaf.tabs,
      contains('Hukuk/Anayasa.md'),
    );
    await controller.toggleBookmark('Hukuk/Anayasa.md');
    expect(controller.isBookmarked('Hukuk/Anayasa.md'), isTrue);
    expect(
      await File(p.join(tempDir.path, '.graphink', 'bookmarks.json')).exists(),
      isTrue,
    );

    // Property editing writes through Rust ops and refreshes the graph note.
    await controller.setSelectedNoteProperty('status', 'yayında');
    expect(
      controller.selectedNode!.note!.rawContent,
      contains('status: "yayında"'),
    );
    await controller.removeSelectedNoteProperty('status');
    expect(
      controller.selectedNode!.note!.rawContent,
      isNot(contains('status:')),
    );

    // Version history snapshot was created by the property writes.
    final history = await controller.versionHistoryForSelected();
    expect(history, isNotEmpty);
    await controller.restoreHistoryVersion(history.last.id);
    expect(
      controller.selectedNode!.note!.rawContent,
      contains('tags: [hukuk]'),
    );
    expect(
      controller.selectedNode!.note!.rawContent,
      isNot(contains('yayında')),
    );

    // Rename rewrites links and creates a folder through Rust ops.
    await controller.renameEntry('Hukuk/Anayasa.md', 'Hukuk/Temel Kanun.md');
    expect(
      File(p.join(tempDir.path, 'Hukuk', 'Temel Kanun.md')).existsSync(),
      isTrue,
    );
    expect(
      controller.snapshot.notes.any(
        (n) => n.relativePath == 'Hukuk/Temel Kanun.md',
      ),
      isTrue,
    );
    await controller.createFolder('Yeni Klasör');
    expect(Directory(p.join(tempDir.path, 'Yeni Klasör')).existsSync(), isTrue);
    expect(controller.vaultFolders, contains('Yeni Klasör'));

    // Trash + trash listing + restore.
    final trashPath = await controller.trashEntry('Hukuk/Temel Kanun.md');
    expect(trashPath, isNotNull);
    expect(
      controller.snapshot.notes.any(
        (n) => n.relativePath == 'Hukuk/Temel Kanun.md',
      ),
      isFalse,
    );
    final trashEntries = await controller.loadTrashEntries();
    expect(trashEntries, contains(trashPath));
    await controller.restoreTrashEntry(trashPath!);
    expect(controller.snapshot.notes.length, 2);

    // Templates render placeholders and templateNotes finds the folder.
    final templates = controller.templateNotes();
    expect(templates.map((n) => n.title), contains('Temel'));
    final rendered = controller.renderTemplate(
      templates.first.body,
      title: 'Deneme',
      now: DateTime(2026, 12, 26, 15, 30),
    );
    expect(rendered, contains('# Deneme'));
    expect(rendered, contains('2026-12-26'));

    // Search & quick switch against the disk vault.
    final search = await controller.searchNotes('ilk surum');
    expect(search.total, 1);
    final quick = await controller.quickSwitch('temel');
    expect(quick.first.path, 'Hukuk/Temel Kanun.md');

    // Conflict detection: external edit must not be overwritten silently.
    controller.selectNode('hukuk/temel kanun');
    final currentNote = controller.selectedNode!.note!;
    await File(notePath).writeAsString('# Diskten değişti\n');
    await File(p.join(tempDir.path, 'Hukuk', 'Temel Kanun.md'))
        .writeAsString('# Diskten değişti\n');
    await expectLater(
      controller.saveSelectedNote('# Benim sürümüm\n'),
      throwsA(isA<NoteSaveConflictException>()),
    );
    expect(
      await File(p.join(tempDir.path, 'Hukuk', 'Temel Kanun.md'))
          .readAsString(),
      '# Diskten değişti\n',
    );
    expect(currentNote.relativePath, 'Hukuk/Temel Kanun.md');

    // UI preferences persist in .graphink/settings.json.
    await controller.setFontScale(1.15);
    await controller.setReducedMotion(true);
    await controller.setDailyFolder('Günlük/2026');
    final controller2 = WorkspaceController(preferences: prefs);
    addTearDown(controller2.dispose);
    await controller2.openVaultDirectory(tempDir.path);
    expect(controller2.fontScale, 1.15);
    expect(controller2.reducedMotion, isTrue);
    expect(controller2.dailyFolder, 'Günlük/2026');
    expect(controller2.isBookmarked('Hukuk/Anayasa.md'), isTrue);
  });
}
