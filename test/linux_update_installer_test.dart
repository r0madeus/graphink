import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/update/linux_update_installer.dart';
import 'package:path/path.dart' as p;

Future<void> _writeBundle(
  Directory bundle, {
  required String exeContent,
  required String libContent,
}) async {
  await Directory(p.join(bundle.path, 'lib')).create(recursive: true);
  await File(p.join(bundle.path, 'locus')).writeAsString(exeContent);
  await File(p.join(bundle.path, 'lib', 'libapp.so')).writeAsString(
    libContent,
  );
}

void main() {
  test('detects writable release bundle vs dev layout', () async {
    if (!Platform.isLinux) return;
    final root = await Directory.systemTemp.createTemp('locus_linux_detect_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    final release = Directory(p.join(root.path, 'locus-release'));
    await _writeBundle(release, exeContent: 'old-exe', libContent: 'old-lib');
    expect(
      LinuxUpdateInstaller.canSelfUpdateSync(
        p.join(release.path, 'locus'),
      ),
      isTrue,
    );

    final dev = Directory(p.join(root.path, 'dev-bundle'));
    await dev.create();
    final devExe = File(p.join(dev.path, 'locus'));
    await devExe.writeAsString('dev');
    expect(LinuxUpdateInstaller.canSelfUpdateSync(devExe.path), isFalse);
  });

  test(
    'stages tar.gz release and swaps it into the running bundle atomically',
    () async {
      if (!Platform.isLinux) return;
      final root = await Directory.systemTemp.createTemp('locus_linux_swap_');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });

      final oldBundle = Directory(p.join(root.path, 'bundle'));
      await _writeBundle(
        oldBundle,
        exeContent: '#!/bin/sh\necho old\n',
        libContent: 'old-lib',
      );

      final newSource = Directory(p.join(root.path, 'new-source'));
      await _writeBundle(
        newSource,
        exeContent: '#!/bin/sh\necho new\n',
        libContent: 'new-lib',
      );
      final archive = p.join(root.path, 'Locus-0.12.0-linux-x64.tar.gz');
      final tarCreate = await Process.run('tar', <String>[
        '-czf',
        archive,
        '-C',
        newSource.path,
        '.',
      ]);
      expect(tarCreate.exitCode, 0, reason: tarCreate.stderr.toString());

      final staging = await LinuxUpdateInstaller.stageArchive(
        archivePath: archive,
        executablePath: p.join(oldBundle.path, 'locus'),
      );
      addTearDown(() async {
        if (await staging.exists()) await staging.delete(recursive: true);
      });
      expect(p.dirname(staging.path), root.path);
      expect(
        await File(p.join(staging.path, 'locus')).readAsString(),
        contains('echo new'),
      );
      expect(
        await File(p.join(staging.path, 'lib', 'libapp.so')).readAsString(),
        'new-lib',
      );

      final swapped = await LinuxUpdateInstaller.swapForTesting(
        bundleDir: oldBundle.path,
        stagingDir: staging.path,
      );
      expect(
        swapped.exitCode,
        0,
        reason: '${swapped.stdout} ${swapped.stderr}',
      );
      expect(
        await File(p.join(oldBundle.path, 'locus')).readAsString(),
        contains('echo new'),
      );
      expect(
        await File(
          p.join(oldBundle.path, 'lib', 'libapp.so'),
        ).readAsString(),
        'new-lib',
      );
      expect(await staging.exists(), isFalse);
      final leftovers = root
          .listSync()
          .map((e) => p.basename(e.path))
          .where((name) => name.contains('.bak'))
          .toList();
      expect(leftovers, isEmpty);
    },
  );
}
