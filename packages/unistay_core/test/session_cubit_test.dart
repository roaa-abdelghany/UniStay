import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// Lets the auth and profile streams deliver their events.
Future<void> _settle([Duration extra = Duration.zero]) =>
    Future<void>.delayed(const Duration(milliseconds: 20) + extra);

/// What is left on the device under the app's own keys.
Future<Set<String>> _kept() async => (await SharedPreferences.getInstance()).getKeys();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('what the device remembers', () {
    late FakeAuthRepository auth;
    late LocalStore local;
    late SessionCubit cubit;

    setUp(() {
      SharedPreferences.setMockInitialValues({
        'v1/${studentProfile.id}/compare': '{"savedAt": 0, "value": {}}',
        'v1/someone-else/compare': '{"savedAt": 0, "value": {}}',
        'unistay_language': 'ar',
      });
      auth = FakeAuthRepository();
      local = LocalStore();
      cubit = SessionCubit(auth: auth, users: FakeUserRepository(profile: studentProfile), local: local);
      addTearDown(cubit.close);
    });

    Future<void> signIn([String? uid]) async {
      auth.emitUid(uid ?? studentProfile.id);
      await _settle();
    }

    test('signing in removes what other accounts left', () async {
      await signIn();

      expect(await _kept(), {'v1/${studentProfile.id}/compare', 'unistay_language'});
    });

    test('signing out removes the account\'s data, and a late write does not bring it back', () async {
      await signIn();

      final actions = UniStayActions(buildServices(auth: auth));
      await actions.signOut();
      await _settle();
      await local.write(studentProfile.id, LocalStore.compare, {'ids': <String>[]});

      expect(await _kept(), {'unistay_language'});
    });

    test('a session the server ends (a deleted account) removes it too', () async {
      await signIn();

      auth.emitUid(null);
      await _settle();

      expect(await _kept(), {'unistay_language'});
    });

    test('another account taking over without a sign-out removes the previous one\'s data', () async {
      await signIn();

      await signIn('second');

      expect(await _kept(), {'unistay_language'});
    });

    test('the same account can save again after signing back in', () async {
      await signIn();
      auth.emitUid(null);
      await _settle();
      await signIn();

      await local.write(studentProfile.id, LocalStore.compare, {'ids': <String>[]});

      expect(await _kept(), contains('v1/${studentProfile.id}/compare'));
    });

    // Changed on purpose: a session can end while the app is closed, or the app can be stopped before
    // a sign-out's clearing is done, and then nothing of that account may stay.
    test('an app that starts signed out removes what any account left', () async {
      auth.emitUid(null);
      await _settle();

      expect(await _kept(), {'unistay_language'});
    });
  });

  test('a profile with the wrong role is signed out and never authenticates', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      requiredRole: UserRole.landlord,
    );
    addTearDown(cubit.close);

    auth.emitUid(studentProfile.id);
    await _settle();

    expect(auth.signOutCalls, 1);
    expect(cubit.state.isAuthenticated, isFalse);
  });

  test('a matching role authenticates without signing out', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      requiredRole: UserRole.student,
    );
    addTearDown(cubit.close);

    auth.emitUid(studentProfile.id);
    await _settle();

    expect(auth.signOutCalls, 0);
    expect(cubit.state.isAuthenticated, isTrue);
    expect(cubit.profile?.id, studentProfile.id);
  });

  test('a signed-in account with no profile is signed out after the timeout', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: null),
      profileTimeout: const Duration(milliseconds: 30),
    );
    addTearDown(cubit.close);

    auth.emitUid('orphan');
    await _settle();
    expect(auth.signOutCalls, 0, reason: 'not before the timeout');

    await _settle(const Duration(milliseconds: 60));
    expect(auth.signOutCalls, 1);
    expect(cubit.state.isAuthenticated, isFalse);
  });

  test('closing the cubit cancels a pending missing-profile timeout', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: null),
      profileTimeout: const Duration(milliseconds: 30),
    );

    auth.emitUid('orphan');
    await _settle();
    await cubit.close();

    await _settle(const Duration(milliseconds: 60));
    expect(auth.signOutCalls, 0);
  });

  test('the missing-profile timeout waits while it is held, then starts afresh', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: null),
      profileTimeout: const Duration(milliseconds: 80),
    );
    addTearDown(cubit.close);
    auth.emitUid('new');
    await _settle();

    // The timeout is already running when the hold begins.
    final choice = Completer<String>();
    final held = cubit.holdProfileTimeout(() => choice.future);
    await _settle(const Duration(milliseconds: 150));
    expect(auth.signOutCalls, 0, reason: 'held');

    choice.complete('landlord');
    expect(await held, 'landlord');
    await _settle();
    expect(auth.signOutCalls, 0, reason: 'a full timeout again');

    await _settle(const Duration(milliseconds: 110));
    expect(auth.signOutCalls, 1);
  });

  test('a hold that begins before the profile is found missing also waits, and ends when it fails', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: null),
      profileTimeout: const Duration(milliseconds: 30),
    );
    addTearDown(cubit.close);
    final choice = Completer<void>();
    final held = cubit.holdProfileTimeout(() => choice.future);
    final failed = expectLater(held, throwsStateError);

    auth.emitUid('new');
    await _settle(const Duration(milliseconds: 60));
    expect(auth.signOutCalls, 0);

    choice.completeError(StateError('dialog failed'));
    await failed;
    await _settle(const Duration(milliseconds: 60));
    expect(auth.signOutCalls, 1);
  });

  test('releasing a hold starts no timeout once there is a profile', () async {
    final auth = FakeAuthRepository();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      profileTimeout: const Duration(milliseconds: 30),
    );
    addTearDown(cubit.close);

    await cubit.holdProfileTimeout(() async {
      auth.emitUid(studentProfile.id);
      await _settle();
    });
    await _settle(const Duration(milliseconds: 60));

    expect(auth.signOutCalls, 0);
    expect(cubit.state.isAuthenticated, isTrue);
  });

  test('enables push for a profile that wants it, and disables it when the toggle is off', () async {
    final auth = FakeAuthRepository();
    final push = FakePushGateway();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      push: push,
    );
    addTearDown(cubit.close);

    auth.emitUid(studentProfile.id);
    await _settle();
    expect(push.enabledFor, [studentProfile.id]);

    await cubit.updateProfile(studentProfile.copyWith(pushEnabled: false));
    expect(push.disabledFor, [studentProfile.id]);
  });

  test('a session that ends by itself still invalidates the push token', () async {
    final auth = FakeAuthRepository();
    final push = FakePushGateway();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      push: push,
    );
    addTearDown(cubit.close);
    auth.emitUid(studentProfile.id);
    await _settle();
    expect(push.invalidations, 0);

    // The server ended the session: nothing in the app asked to sign out.
    auth.emitUid(null);
    await _settle();
    expect(push.invalidations, 1);
    expect(push.disabledFor, isEmpty);
  });

  test('push waits for a verified email, then registers once', () async {
    final auth = FakeAuthRepository(verified: false);
    final push = FakePushGateway();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      push: push,
    );
    addTearDown(cubit.close);
    auth.emitUid(studentProfile.id);
    await _settle();
    cubit.refreshPush();
    expect(push.enabledFor, isEmpty);

    // The link in the email was opened and the account reloaded.
    auth.verified = true;
    cubit.refreshPush();
    cubit.refreshPush();
    expect(push.enabledFor, [studentProfile.id]);
  });

  test('an unverified account can still turn push off', () async {
    final auth = FakeAuthRepository(verified: false);
    final push = FakePushGateway();
    final cubit = SessionCubit(
      auth: auth,
      users: FakeUserRepository(profile: studentProfile),
      push: push,
    );
    addTearDown(cubit.close);
    auth.emitUid(studentProfile.id);
    await _settle();

    await cubit.updateProfile(studentProfile.copyWith(pushEnabled: false));
    expect(push.disabledFor, [studentProfile.id]);
  });
}
