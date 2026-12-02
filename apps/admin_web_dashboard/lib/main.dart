import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/widgets.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = _currentOptions();
  if (options == null) {
    runApp(const FirebaseNotSetUpApp(appFolder: 'apps/admin_web_dashboard'));
    return;
  }
  if (!await startFirebase(options)) {
    throw StateError('An emulator build needs the $emulatorProjectId project.');
  }
  await bootstrapPlatform();
  runApp(AdminApp(services: UniStayServices.firebase(), splash: true));
}

FirebaseOptions? _currentOptions() {
  try {
    return DefaultFirebaseOptions.currentPlatform;
  } on UnsupportedError {
    return null;
  }
}
