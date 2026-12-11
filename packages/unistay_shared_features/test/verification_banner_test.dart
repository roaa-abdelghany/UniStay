import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _student = UserProfile(
  id: 'u1',
  name: 'Seun Daniel',
  email: 'seun@uni.edu',
  role: UserRole.student,
);

/// Pumps the banner over a signed-in session. The caller sets [FakeAuthRepository.emailVerified] first.
Future<void> _pump(WidgetTester tester, FakeAuthRepository auth,
    {FakePushGateway? push, ResendCooldown? cooldown}) async {
  final users = FakeUserRepository(profile: _student);
  final services = fakeServices(auth: auth, users: users, cooldown: cooldown);
  final session = SessionCubit(auth: auth, users: users, push: push);
  addTearDown(session.close);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,

          theme: AppTheme.light,
          home: const Scaffold(body: VerificationBanner()),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('an unverified account sees the banner with its email and both actions', (tester) async {
    final auth = FakeAuthRepository(uid: _student.id)..emailVerified = false;
    await _pump(tester, auth);

    expect(find.textContaining('user@example.test'), findsOneWidget);
    expect(find.text('Resend email'), findsOneWidget);
    expect(find.text('I have verified'), findsOneWidget);
  });

  testWidgets('a verified account sees no banner', (tester) async {
    final auth = FakeAuthRepository(uid: _student.id)..emailVerified = true;
    await _pump(tester, auth);

    expect(find.text('Resend email'), findsNothing);
    expect(find.text('I have verified'), findsNothing);
  });

  testWidgets('resend sends the verification email and says so', (tester) async {
    final auth = FakeAuthRepository(uid: _student.id)..emailVerified = false;
    await _pump(tester, auth);

    await tester.tap(find.text('Resend email'));
    await tester.pump();

    expect(auth.verificationEmailsSent, hasLength(1));
    expect(find.text('Verification email sent to user@example.test.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('after a send, resending waits 60 seconds and counts them down', (tester) async {
    var now = DateTime(2026, 11, 30, 12);
    final auth = FakeAuthRepository(uid: _student.id)..emailVerified = false;
    await _pump(tester, auth, cooldown: ResendCooldown(clock: () => now));

    await tester.tap(find.text('Resend email'));
    await tester.pump();
    expect(find.text('Resend in 60 s'), findsOneWidget);
    expect(find.text('Resend email'), findsNothing);

    await tester.tap(find.text('Resend in 60 s'));
    await tester.pump();
    expect(auth.verificationEmailsSent, hasLength(1));

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend in 59 s'), findsOneWidget);

    now = now.add(const Duration(seconds: 59));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Resend email'));
    await tester.pump();
    expect(auth.verificationEmailsSent, hasLength(2));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a banner shown just after signing up starts counting', (tester) async {
    final auth = FakeAuthRepository(uid: _student.id)..emailVerified = false;
    final cooldown = ResendCooldown(clock: () => DateTime(2026, 11, 30, 12))..start(_student.id);
    await _pump(tester, auth, cooldown: cooldown);

    expect(find.text('Resend in 60 s'), findsOneWidget);
  });

  testWidgets('I have verified hides the banner once the account is verified', (tester) async {
    final auth = FakeAuthRepository(uid: _student.id)..emailVerified = false;
    final push = FakePushGateway();
    await _pump(tester, auth, push: push);
    expect(push.enabled, isEmpty);

    // The user clicks the link in the email; the next reload sees it.
    auth.emailVerified = true;
    await tester.tap(find.text('I have verified'));
    await tester.pump();
    expect(push.enabled, [_student.id]);

    expect(find.text('Resend email'), findsNothing);
    expect(find.text('Email verified. Thank you!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });
}
