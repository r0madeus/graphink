import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'core/deep_link_service.dart';
import 'core/file_viewer_registry.dart';
import 'core/locus_core.dart';
import 'ui/file_viewers.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  MediaKit.ensureInitialized();
  registerExtraFileViewers(FileViewerRegistry.instance);
  await LocusCore.ensureInitialized();
  await DeepLinkService.initialize(args);
  runApp(const LocusApp());
}
