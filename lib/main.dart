import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/deep_link_service.dart';
import 'core/graphink_core.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await GraphinkCore.ensureInitialized();
  await DeepLinkService.initialize(args);
  runApp(const GraphinkApp());
}
