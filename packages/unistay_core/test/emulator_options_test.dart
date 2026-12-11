import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';

void main() {
  const web = FirebaseOptions(
    apiKey: 'live-key',
    appId: 'app',
    messagingSenderId: 'sender',
    projectId: 'project',
    authDomain: 'project.firebaseapp.com',
    storageBucket: 'project.firebasestorage.app',
  );
  const native = FirebaseOptions(
    apiKey: 'live-key',
    appId: 'app',
    messagingSenderId: 'sender',
    projectId: 'project',
    storageBucket: 'project.firebasestorage.app',
  );

  test('an emulator build names the demo project, its bucket and a key no live project accepts', () {
    for (final live in [web, native]) {
      final options = emulatorSafeOptions(live, emulators: true);
      expect(options.projectId, 'demo-unistay');
      expect(options.storageBucket, 'demo-unistay.appspot.com');
      expect(options.apiKey, isNot(live.apiKey));
      expect(options.apiKey, hasLength(39));
      // Nothing of the live project's names is left where it could be addressed.
      expect(options.toString(), isNot(contains('project.f')));
    }
    expect(emulatorSafeOptions(web, emulators: true).authDomain, 'demo-unistay.firebaseapp.com');
    expect(emulatorSafeOptions(native, emulators: true).authDomain, isNull);
  });

  test('production builds get their options unchanged', () {
    for (final live in [web, native]) {
      expect(emulatorSafeOptions(live, emulators: false), same(live));
      // A build without --dart-define=USE_EMULATORS=true, as this test run is.
      expect(emulatorSafeOptions(live), same(live));
    }
  });

  group('startFirebase', () {
    test('a production build starts with its own options', () async {
      FirebaseOptions? given;
      final ok = await startFirebase(native, emulators: false, initialize: (o) async => given = o);
      expect(ok, isTrue);
      expect(given, same(native));
    });

    test('an emulator build starts on the demo project', () async {
      expect(await startFirebase(web, emulators: true, initialize: (o) async => o), isTrue);
    });

    test('an emulator build whose native app is configured for a real project does not go on', () async {
      Future<FirebaseOptions> duplicate(FirebaseOptions o) async =>
          throw FirebaseException(plugin: 'core', code: 'duplicate-app');

      expect(await startFirebase(native, emulators: true, initialize: duplicate), isFalse);
      // Also when the existing app is handed back instead of an error.
      expect(await startFirebase(native, emulators: true, initialize: (_) async => native), isFalse);
    });

    test('any other failure is not hidden', () async {
      Future<FirebaseOptions> broken(FirebaseOptions o) async =>
          throw FirebaseException(plugin: 'core', code: 'duplicate-app');

      await expectLater(startFirebase(native, emulators: false, initialize: broken), throwsA(isA<FirebaseException>()));
    });
  });
}
