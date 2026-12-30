import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/update/linux_update_installer.dart';
import 'package:path/path.dart' as p;

const List<int> _elfHeader = <int>[0x7F, 0x45, 0x4C, 0x46];

void main() {
  test('resolves APPIMAGE env and detects writable AppImage', () async {
    if (!Platform.isLinux) return;
    final root = await Directory.systemTemp.createTemp('locus_appimage_det_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    expect(
      LinuxUpdateInstaller.resolveAppImagePath(const <String, String>{}),
      isNull,
    );
    expect(
      LinuxUpdateInstaller.resolveAppImagePath(const <String, String>{
        'APPIMAGE': '   ',
      }),
      isNull,
    );

    final appImage = File(p.join(root.path, 'Locus-0.16.0-linux-x64.AppImage'));
    await appImage.writeAsBytes(<int>[..._elfHeader, 1, 2, 3]);

    final resolved = LinuxUpdateInstaller.resolveAppImagePath(<String, String>{
      'APPIMAGE': appImage.path,
    });
    expect(resolved, appImage.resolveSymbolicLinksSync());
    expect(LinuxUpdateInstaller.canSelfUpdateSync(resolved), isTrue);

    final missing = p.join(root.path, 'missing.AppImage');
    expect(LinuxUpdateInstaller.canSelfUpdateSync(missing), isFalse);
  });

  test('rejects non-ELF downloads before staging', () async {
    if (!Platform.isLinux) return;
    final root = await Directory.systemTemp.createTemp('locus_appimage_bad_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    final target = File(p.join(root.path, 'Locus.AppImage'));
    await target.writeAsBytes(<int>[..._elfHeader, 0]);
    final badDownload = File(p.join(root.path, 'download.AppImage'));
    await badDownload.writeAsString('<html>not an elf</html>');

    await expectLater(
      () => LinuxUpdateInstaller.stageAppImage(
        downloadedPath: badDownload.path,
        targetAppImagePath: target.path,
      ),
      throwsFormatException,
    );
  });

  test(
    'stages AppImage release and swaps it atomically in place',
    () async {
      if (!Platform.isLinux) return;
      final root = await Directory.systemTemp.createTemp('locus_appimage_swp_');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });

      final installDir = Directory(p.join(root.path, 'apps'));
      final cacheDir = Directory(p.join(root.path, 'cache'));
      await installDir.create();
      await cacheDir.create();

      final runningAppImage = File(p.join(installDir.path, 'Locus.AppImage'));
      await runningAppImage.writeAsBytes(<int>[
        ..._elfHeader,
        ...'old-version'.codeUnits,
      ]);

      final downloadedAppImage = File(
        p.join(cacheDir.path, 'Locus-0.17.0-linux-x64.AppImage'),
      );
      await downloadedAppImage.writeAsBytes(<int>[
        ..._elfHeader,
        ...'new-version'.codeUnits,
      ]);

      final staged = await LinuxUpdateInstaller.stageAppImage(
        downloadedPath: downloadedAppImage.path,
        targetAppImagePath: runningAppImage.path,
      );
      addTearDown(() async {
        if (await staged.exists()) await staged.delete();
      });

      expect(p.dirname(staged.path), installDir.path);
      final stat = await staged.stat();
      expect(stat.mode & 0x49, isNot(0)); // executable bit set

      final swapped = await LinuxUpdateInstaller.swapForTesting(
        targetAppImagePath: runningAppImage.path,
        stagedAppImagePath: staged.path,
      );
      expect(
        swapped.exitCode,
        0,
        reason: '${swapped.stdout} ${swapped.stderr}',
      );

      final updatedBytes = await runningAppImage.readAsBytes();
      expect(
        String.fromCharCodes(updatedBytes.skip(4)),
        'new-version',
      );
      expect(await staged.exists(), isFalse);
      final leftovers = installDir
          .listSync()
          .map((e) => p.basename(e.path))
          .where((name) => name.contains('.bak'))
          .toList();
      expect(leftovers, isEmpty);
    },
  );
}
