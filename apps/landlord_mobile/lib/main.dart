import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = _currentOptions();
  if (options == null) {
    runApp(const FirebaseNotSetUpApp(appFolder: 'apps/landlord_mobile'));
    return;
  }
  // An emulator build runs against the demo project or not at all.
  if (!await startFirebase(options)) {
    runApp(const FirebaseNotSetUpApp.emulator());
    return;
  }
  await bootstrapPlatform();
  // On web, an email action link (verify, reset, recover) opens its own page instead of the app.
  runApp(await actionLinkStartApp(Uri.base) ?? const LandlordApp());
}

/// Null when this platform has no Firebase configuration. Only that error is caught.
FirebaseOptions? _currentOptions() {
  try {
    return DefaultFirebaseOptions.currentPlatform;
  } on UnsupportedError {
    return null;
  }
}
