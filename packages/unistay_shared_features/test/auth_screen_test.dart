import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _resetMessage = 'If an account exists for that email, a reset link has been sent.';

Future<void> _pumpLogin(WidgetTester tester, FakeAuthRepository auth) async {
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: fakeServices(auth: auth),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,

        theme: AppTheme.light,
        home: const AuthScreen(mode: AuthMode.login, role: UserRole.student),
      ),
    ),
  );
  await tester.pump();
}

Finder get _emailField => find.byType(TextFormField).at(0);
Finder get _passwordField => find.byType(TextFormField).at(1);

void main() {
  testWidgets('sign in rejects a malformed email before calling the repository', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpLogin(tester, auth);

    await tester.enterText(_emailField, 'not-an-email');
    await tester.enterText(_passwordField, '123456');
    await tester.tap(find.text('Sign In'));
    await tester.pump();

    expect(find.text('Please enter a valid email address.'), findsOneWidget);
    expect(auth.signInCalls, isEmpty);
  });

  testWidgets('an address without a dot after the @ is rejected', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpLogin(tester, auth);

    await tester.enterText(_emailField, 'name@university');
    await tester.enterText(_passwordField, '123456');
    await tester.tap(find.text('Sign In'));
    await tester.pump();

    expect(find.text('Please enter a valid email address.'), findsOneWidget);
    expect(auth.signInCalls, isEmpty);
  });

  testWidgets('forgot password sends a reset for the trimmed email and shows the neutral message',
      (tester) async {
    final auth = FakeAuthRepository();
    await _pumpLogin(tester, auth);

    await tester.enterText(_emailField, '  seun@uni.edu  ');
    await tester.tap(find.text('Forgot password?'));
    await tester.pump();

    expect(auth.resetEmails, ['seun@uni.edu']);
    expect(find.text(_resetMessage), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // let the toast timer finish
  });

  testWidgets('forgot password rejects an invalid email without calling the repository', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpLogin(tester, auth);

    await tester.enterText(_emailField, 'nope');
    await tester.tap(find.text('Forgot password?'));
    await tester.pump();

    expect(find.text('Please enter a valid email address.'), findsOneWidget);
    expect(auth.resetEmails, isEmpty);
  });

  testWidgets('forgot password shows repository failures inline', (tester) async {
    final auth = FakeAuthRepository()..resetFailure = const AppFailure('Too many attempts. Try again later.');
    await _pumpLogin(tester, auth);

    await tester.enterText(_emailField, 'seun@uni.edu');
    await tester.tap(find.text('Forgot password?'));
    await tester.pump();

    expect(find.text('Too many attempts. Try again later.'), findsOneWidget);
    expect(find.text(_resetMessage), findsNothing);
  });

  testWidgets('submitting from the keyboard while busy does not sign in twice', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpLogin(tester, auth);

    await tester.enterText(_emailField, 'seun@uni.edu');
    await tester.enterText(_passwordField, '123456');
    await tester.tap(_passwordField);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(auth.signInCalls, hasLength(1));
  });

  testWidgets('login mode exposes password autofill hints', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpLogin(tester, auth);

    final field = tester.widget<TextField>(find.descendant(of: _passwordField, matching: find.byType(TextField)));
    expect(field.autofillHints, contains(AutofillHints.password));
  });
}
