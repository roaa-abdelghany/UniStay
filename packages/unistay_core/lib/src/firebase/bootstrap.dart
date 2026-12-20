import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'emulators.dart';

/// Platform setup for every app's `main.dart`, called once after `Firebase.initializeApp`.
///
/// Emulator builds connect to the local emulators and skip App Check. Other builds activate
/// App Check (web only when `RECAPTCHA_SITE_KEY` is set). On Android and iOS, Flutter and
/// uncaught errors go to Crashlytics; collection is off in debug and emulator builds.
/// Apart from the emulator connection, every step is best-effort: a failure must not stop the
/// app from starting.
Future<void> bootstrapPlatform() async {
  const emulators = bool.fromEnvironment('USE_EMULATORS');

  if (emulators) {
    // Not best-effort: carrying on would run an emulator build against the live project.
    await useEmulatorsIfRequested();
  }

  // These steps do not depend on one another, so they run together instead of one after the other.
  await Future.wait([
    // Date formats for the Arabic locale need their symbols loaded before the first
    // `formatDate(…, locale: 'ar')`.
    _attempt(() => initializeDateFormatting('ar')),
    if (!emulators) _attempt(_activateAppCheck),
    if (!kIsWeb && _isMobile)
      _attempt(() => FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode && !emulators)),
  ]);

  if (!kIsWeb && _isMobile) {
    FlutterError.onError = (details) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }
}

bool get _isMobile =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

Future<void> _activateAppCheck() async {
  if (kIsWeb) {
    const siteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');
    if (siteKey.isEmpty) return;
    await FirebaseAppCheck.instance.activate(
      webProvider: ReCaptchaEnterpriseProvider(siteKey),
    );
    return;
  }
  await FirebaseAppCheck.instance.activate(
    androidProvider: kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
    appleProvider:
        kDebugMode ? AppleProvider.debug : AppleProvider.appAttestWithDeviceCheckFallback,
  );
}

Future<void> _attempt(Future<void> Function() step) async {
  try {
    await step();
  } catch (_) {
    // Deliberately ignored: the app must keep starting without this step.
  }
}
