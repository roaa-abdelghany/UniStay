import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// A failed Cloud Functions call, as the plugin reports it.
class _Failed implements FirebaseFunctionsException {
  _Failed(this.code);

  @override
  final String code;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

Matcher _failsWith(String code) => throwsA(isA<AppFailure>().having((f) => f.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the email code calls', () {
    final calls = <(String, Map<String, Object?>)>[];
    FunctionsEmailCodeRepository repository(Object? answer, {bool emulators = false}) {
      calls.clear();
      return FunctionsEmailCodeRepository(
        emulators: emulators,
        call: (name, data) async {
          calls.add((name, data));
          if (answer is Exception) throw answer;
          return answer;
        },
      );
    }

    test('send the language, whether a new code is wanted, and the code', () async {
      await repository({'status': 'sent'}).send(language: 'ar', fresh: true);
      expect(calls.single.$1, 'sendEmailCode');
      expect(calls.single.$2, {'language': 'ar', 'fresh': true});
      final check = await repository({'status': 'wrong', 'triesLeft': 2}).confirm('012345');
      expect(calls.single.$1, 'confirmEmailCode');
      expect(calls.single.$2, {'code': '012345'});
      expect((check.status, check.triesLeft), (EmailCodeCheckStatus.wrong, 2));
    });

    test('a build that is not an emulator build keeps no test code', () async {
      const answer = {'status': 'sent', 'testCode': '123456'};
      expect((await repository(answer).send(language: 'en')).testCode, isNull);
      expect((await repository(answer, emulators: true).send(language: 'en')).testCode, '123456');
      // This test run is not one, and that is the default.
      expect(FunctionsEmailCodeRepository().emulators, isFalse);
    });

    test('functions that are not deployed mean there are no codes', () async {
      for (final code in ['not-found', 'unimplemented']) {
        final sent = await repository(_Failed(code)).send(language: 'en');
        expect(sent.status, EmailCodeSendStatus.unavailable);
      }
    });

    test('a server that is not reached is a network failure', () async {
      for (final code in ['unavailable', 'deadline-exceeded', 'internal', 'unknown']) {
        await expectLater(repository(_Failed(code)).send(language: 'en'), _failsWith(FailureCodes.networkFailed));
        await expectLater(repository(_Failed(code)).confirm('123456'), _failsWith(FailureCodes.networkFailed));
      }
    });

    test('other refusals and answers that make no sense are failures', () async {
      for (final answer in [
        _Failed('aborted'),
        _Failed('unauthenticated'),
        _Failed('resource-exhausted'),
        'nonsense',
        null,
        <String, Object?>{'status': 'nonsense'},
      ]) {
        await expectLater(repository(answer).send(language: 'en'), _failsWith(FailureCodes.somethingWrong));
        await expectLater(repository(answer).confirm('123456'), _failsWith(FailureCodes.somethingWrong));
      }
      await expectLater(repository(_Failed('not-found')).confirm('123456'), _failsWith(FailureCodes.somethingWrong));
    });
  });

  test('a wait can be longer than the usual one', () {
    var now = DateTime(2026, 12, 1, 12);
    final wait = ResendCooldown(clock: () => now)..start('u', const Duration(hours: 2));
    expect(wait.secondsLeft('u'), 7200);
    now = now.add(const Duration(hours: 1, minutes: 59));
    expect(wait.secondsLeft('u'), 60);
    // A clock set back cannot lengthen it.
    now = DateTime(2026, 11, 1);
    expect(wait.secondsLeft('u'), 7200);
    wait.start('u');
    expect(wait.secondsLeft('u'), 60);
  });

  group('the step after sign up', () {
    late FakeAuthRepository auth;
    late SessionCubit cubit;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      auth = FakeAuthRepository(verified: false);
      cubit = SessionCubit(auth: auth, users: FakeUserRepository(profile: studentProfile));
      addTearDown(cubit.close);
    });

    Future<void> signIn() async {
      auth.emitUid(studentProfile.id);
      await _settle();
    }

    test('is part of the session that follows, until it is done with', () async {
      cubit.expectEmailStep();
      await signIn();
      expect(cubit.state.emailStep, isTrue);
      cubit.finishEmailStep();
      expect(cubit.state.isAuthenticated, isTrue);
      expect(cubit.state.emailStep, isFalse);
    });

    test('is not asked of a sign-in', () async {
      await signIn();
      expect(cubit.state.emailStep, isFalse);
    });

    test('is not asked of an address verified already', () async {
      auth.verified = true;
      cubit.expectEmailStep();
      await signIn();
      expect(cubit.state.emailStep, isFalse);
    });

    test('ends with the session', () async {
      cubit.expectEmailStep();
      await signIn();
      auth.emitUid(null);
      await _settle();
      await signIn();
      expect(cubit.state.emailStep, isFalse);
    });

    test('a verified address is told to the screens', () async {
      cubit.expectEmailStep();
      await signIn();
      final states = <SessionState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);
      auth.verified = true;
      cubit.emailVerified();
      await _settle();
      expect(states.single.isAuthenticated, isTrue);
      expect(states.single.emailStep, isFalse);
    });
  });
}
