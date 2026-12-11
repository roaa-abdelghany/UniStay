import 'package:flutter/widgets.dart';
import 'package:unistay_core/unistay_core.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // An emulator build runs against the demo project or not at all. The admin app is web only, where
  // the options alone decide the project.
  if (!await startFirebase(DefaultFirebaseOptions.currentPlatform)) {
    throw StateError('An emulator build needs the $emulatorProjectId project.');
  }
  await bootstrapPlatform();
  runApp(AdminApp(services: UniStayServices.firebase(), splash: true));
}
