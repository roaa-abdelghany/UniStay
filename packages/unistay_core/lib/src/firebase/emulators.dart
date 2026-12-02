import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// The project of the local emulators. A `demo-` project exists only there: the Firebase tool and
/// SDKs never reach a real project under such an id.
const String emulatorProjectId = 'demo-unistay';

/// The emulators' default Storage bucket for [emulatorProjectId] (the one the functions use).
const String emulatorStorageBucket = '$emulatorProjectId.appspot.com';

/// What `Firebase.initializeApp` is given. An emulator build names the demo project and an API key
/// no live project accepts, so a request that misses the emulators is refused; the emulators accept
/// any key. Every other build gets [options] unchanged.
FirebaseOptions emulatorSafeOptions(
  FirebaseOptions options, {
  bool emulators = const bool.fromEnvironment('USE_EMULATORS'),
}) =>
    emulators
        ? options.copyWith(
            apiKey: 'AIzaSyEmulatorOnlyNotARealKey0000000000',
            projectId: emulatorProjectId,
            storageBucket: emulatorStorageBucket,
            authDomain: options.authDomain == null ? null : '$emulatorProjectId.firebaseapp.com',
          )
        : options;

/// Starts Firebase with [emulatorSafeOptions]. False when this is an emulator build that did not get
/// the demo project, and so must not go on: an Android or iOS build can be configured from its native
/// file (`google-services.json`, `GoogleService-Info.plist`) before Dart runs, and one for a real
/// project cannot be replaced from here. An Android debug build of the combined app is not configured
/// that way: its debug manifest removes `FirebaseInitProvider`, so these options are the ones used.
Future<bool> startFirebase(
  FirebaseOptions options, {
  bool emulators = const bool.fromEnvironment('USE_EMULATORS'),
  Future<FirebaseOptions> Function(FirebaseOptions options)? initialize,
}) async {
  final start = initialize ?? (o) async => (await Firebase.initializeApp(options: o)).options;
  try {
    final started = await start(emulatorSafeOptions(options, emulators: emulators));
    return !emulators || started.projectId == emulatorProjectId;
  } on FirebaseException catch (e) {
    // The native app already exists with other options.
    if (emulators && e.code == 'duplicate-app') return false;
    rethrow;
  }
}

/// Points the SDKs at local emulators when built with --dart-define=USE_EMULATORS=true.
///
/// The host is `localhost` on every platform. On an Android device that is the device itself, so the
/// four ports are forwarded to the computer with `adb reverse` (see docs/TESTING.md). The plugins'
/// own mapping to `10.0.2.2`, an address only an Android emulator knows, is therefore off.
Future<void> useEmulatorsIfRequested() async {
  if (!const bool.fromEnvironment('USE_EMULATORS')) return;
  await FirebaseAuth.instance.useAuthEmulator('localhost', 9099, automaticHostMapping: false);
  // Web release builds refresh a saved session before the emulator can be connected, which
  // leaves Auth on the live server for that page load. Emulator builds keep no session.
  if (kIsWeb) await FirebaseAuth.instance.setPersistence(Persistence.NONE);
  FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8080, automaticHostMapping: false);
  await FirebaseStorage.instance.useStorageEmulator('localhost', 9199, automaticHostMapping: false);
  // The port in firebase.json.
  FirebaseFunctions.instance.useFunctionsEmulator('localhost', 5101, automaticHostMapping: false);
}
