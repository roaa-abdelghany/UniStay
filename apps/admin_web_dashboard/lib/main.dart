import 'package:flutter/widgets.dart';
import 'package:unistay_core/unistay_core.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final configuredApi = ApiConfig.fromEnvironment();
  if (configuredApi.baseUrl.isEmpty) {
    throw StateError('Set UNISTAY_API_URL to use the admin dashboard.');
  }
  // An emulator build runs against the demo project or not at all. The admin app is web only, where
  // the options alone decide the project.
  if (!await startFirebase(DefaultFirebaseOptions.currentPlatform)) {
    throw StateError('An emulator build needs the $emulatorProjectId project.');
  }
  await bootstrapPlatform();
  final adminApi = ApiConfig(
    baseUrl: configuredApi.baseUrl,
    areas: {
      ApiConfig.listings,
      ApiConfig.chat,
      ApiConfig.reviews,
      ApiConfig.bookings,
      ApiConfig.support,
      ApiConfig.billing,
    },
  );
  runApp(AdminApp(
    services: UniStayServices.firebase(
      api: adminApi,
      syncApiAccount: false,
      allowReceiptImages: false,
    ),
    splash: true,
  ));
}
