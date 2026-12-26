import 'package:flutter/material.dart';

import 'app.dart';
import 'core/graphink_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GraphinkCore.ensureInitialized();
  runApp(const GraphinkApp());
}
