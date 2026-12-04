import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

const _owner = 'owner@uni.edu';
const _rightPassword = 'right-pass';
const _expiredText = 'This link has expired or was already used. Open UniStay and request a new email.';
const _notYourAccount =
    "If you did not create this account, do not verify it. Use 'Forgot password' to take it over.";

/// A hand-written gateway. Every call is recorded so tests can check what was applied and when.
class FakeActionCodeGateway implements ActionCodeGateway {
  FakeActionCodeGateway({this.readError, this.providers = const [], this.reloadFails = false});

  /// When set, reading the code (checkCode and verifyResetCode) fails with this code.
  final String? readError;

  /// The other sign-in providers the account has after a sign-in.
  final List<String> providers;

  /// When true, reloading the user fails after the code was applied.
  final bool reloadFails;
  final applied = <String>[];
  final signInAttempts = <String>[];
  final resetEmails = <String>[];
  final confirmedPasswords = <String>[];
  final unlinked = <List<String>>[];
  int reloads = 0;
  bool signedIn = false;

  @override
  Future<ActionCodeDetails> checkCode(String oobCode) async {
    if (readError != null) throw ActionCodeFailure(readError!);
    return const ActionCodeDetails(email: _owner);
  }

  @override
  Future<String> verifyResetCode(String oobCode) async {
    if (readError != null) throw ActionCodeFailure(readError!);
    return _owner;
  }

  @override
  Future<void> applyCode(String oobCode) async => applied.add(oobCode);

  @override
  Future<void> confirmPasswordReset(String oobCode, String newPassword) async => confirmedPasswords.add(newPassword);

  @override
  Future<void> signInWithPassword(String email, String password) async {
    signInAttempts.add(password);
    if (password != _rightPassword) throw const ActionCodeFailure(ActionCodeFailure.wrongPassword);
    signedIn = true;
  }

  @override
  Future<void> reloadCurrentUser() async {
    reloads++;
    if (reloadFails) throw const ActionCodeFailure(ActionCodeFailure.network);
  }

  @override
  Future<void> sendPasswordReset(String email) async => resetEmails.add(email);

  @override
  Future<List<String>> otherSignInProviders() async => signedIn ? providers : const [];

  @override
  Future<void> unlinkProviders(List<String> providerIds) async => unlinked.add(providerIds);
}

ActionLink _link(String mode) => ActionLink(mode: mode, oobCode: 'code-123');

Future<void> _pump(WidgetTester tester, ActionLink link, FakeActionCodeGateway gateway) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: ActionLinkPage(link: link, gateway: gateway),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('parseActionLink', () {
    test('reads mode, code and lang from the query', () {
      final link = parseActionLink(Uri.parse('https://app.test/?mode=verifyEmail&oobCode=abc&lang=ar'));
      expect(link?.mode, 'verifyEmail');
      expect(link?.oobCode, 'abc');
      expect(link?.lang, 'ar');
    });

    test('reads the query inside a hash route', () {
      final link = parseActionLink(Uri.parse('https://app.test/#/?mode=resetPassword&oobCode=xyz&lang=en'));
      expect(link?.mode, 'resetPassword');
      expect(link?.oobCode, 'xyz');
      expect(link?.lang, 'en');
    });

    test('accepts all four action modes', () {
      for (final mode in ['verifyEmail', 'resetPassword', 'recoverEmail', 'verifyAndChangeEmail']) {
        expect(parseActionLink(Uri.parse('https://app.test/?mode=$mode&oobCode=c'))?.mode, mode, reason: mode);
      }
    });

    test('rejects an unknown mode', () {
      expect(parseActionLink(Uri.parse('https://app.test/?mode=signIn&oobCode=c')), isNull);
      expect(parseActionLink(Uri.parse('https://app.test/?mode=verifyemail&oobCode=c')), isNull);
    });

    test('rejects an empty or missing code', () {
      expect(parseActionLink(Uri.parse('https://app.test/?mode=verifyEmail&oobCode=')), isNull);
      expect(parseActionLink(Uri.parse('https://app.test/?mode=verifyEmail')), isNull);
    });

    test('rejects a missing mode and a plain start URL', () {
      expect(parseActionLink(Uri.parse('https://app.test/?oobCode=c')), isNull);
      expect(parseActionLink(Uri.parse('https://app.test/')), isNull);
      expect(parseActionLink(Uri.parse('https://app.test/#/home')), isNull);
    });

    test('lang is optional', () {
      expect(parseActionLink(Uri.parse('https://app.test/?mode=recoverEmail&oobCode=c'))?.lang, isNull);
    });

    test('actionLinkLocale picks Arabic or English and otherwise follows the device', () {
      expect(actionLinkLocale('ar-EG'), const Locale('ar'));
      expect(actionLinkLocale('en'), const Locale('en'));
      expect(actionLinkLocale('fr'), isNull);
      expect(actionLinkLocale(null), isNull);
    });
  });

  group('verifyEmail page', () {
    testWidgets('loading the page applies nothing and shows the account email', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.verifyEmail), gateway);

      expect(find.textContaining(_owner), findsOneWidget);
      expect(gateway.applied, isEmpty);
      expect(gateway.signInAttempts, isEmpty);
    });

    testWidgets('a wrong password verifies nothing and offers a password reset', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.verifyEmail), gateway);

      await tester.enterText(find.byType(TextField), 'guess');
      await tester.tap(find.text('Verify email'));
      await tester.pumpAndSettle();

      expect(gateway.signInAttempts, ['guess']);
      expect(gateway.applied, isEmpty);
      expect(gateway.reloads, 0);
      expect(find.text(_notYourAccount), findsOneWidget);

      await tester.tap(find.text('Send password reset email'));
      await tester.pumpAndSettle();
      expect(gateway.resetEmails, [_owner]);
      expect(gateway.applied, isEmpty);
    });

    testWidgets('the right password applies the code and keeps the person signed in', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.verifyEmail), gateway);

      await tester.enterText(find.byType(TextField), _rightPassword);
      await tester.tap(find.text('Verify email'));
      await tester.pumpAndSettle();

      expect(gateway.applied, ['code-123']);
      expect(gateway.reloads, 1);
      expect(gateway.signedIn, isTrue);
      expect(find.text('Your email is verified. Go back to UniStay to continue.'), findsOneWidget);
      expect(find.text('This browser is now signed in as $_owner.'), findsOneWidget);
    });

    testWidgets('a failing reload after the code is applied still shows the verified message', (tester) async {
      final gateway = FakeActionCodeGateway(reloadFails: true);
      await _pump(tester, _link(ActionMode.verifyEmail), gateway);

      await tester.enterText(find.byType(TextField), _rightPassword);
      await tester.tap(find.text('Verify email'));
      await tester.pumpAndSettle();

      expect(gateway.applied, ['code-123']);
      expect(gateway.reloads, 1);
      expect(find.text('Your email is verified. Go back to UniStay to continue.'), findsOneWidget);
      expect(find.text('Something went wrong. Please try again.'), findsNothing);
    });

    testWidgets('an expired or used code shows the expired message and no form', (tester) async {
      final gateway = FakeActionCodeGateway(readError: ActionCodeFailure.invalidCode);
      await _pump(tester, _link(ActionMode.verifyEmail), gateway);

      expect(find.text(_expiredText), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(gateway.applied, isEmpty);
    });
  });

  group('resetPassword page', () {
    testWidgets('a short password is refused before anything is confirmed', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.resetPassword), gateway);

      await tester.enterText(find.byType(TextField).at(0), '12345');
      await tester.enterText(find.byType(TextField).at(1), '12345');
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();

      expect(find.text('Password must be at least 6 characters.'), findsOneWidget);
      expect(gateway.confirmedPasswords, isEmpty);
    });

    testWidgets('mismatched passwords are refused', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.resetPassword), gateway);

      await tester.enterText(find.byType(TextField).at(0), 'newpass1');
      await tester.enterText(find.byType(TextField).at(1), 'newpass2');
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();

      expect(find.text('The passwords do not match.'), findsOneWidget);
      expect(gateway.confirmedPasswords, isEmpty);
    });

    testWidgets('matching passwords of six or more characters are confirmed', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.resetPassword), gateway);

      await tester.enterText(find.byType(TextField).at(0), 'newpass1');
      await tester.enterText(find.byType(TextField).at(1), 'newpass1');
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();

      expect(gateway.confirmedPasswords, ['newpass1']);
      expect(find.text('Your password was changed. Sign in with the new password.'), findsOneWidget);
    });

    testWidgets('a failed sign-in after the reset still counts as done and lists nothing', (tester) async {
      final gateway = FakeActionCodeGateway(providers: const ['google.com']);
      await _pump(tester, _link(ActionMode.resetPassword), gateway);

      await tester.enterText(find.byType(TextField).at(0), 'newpass1');
      await tester.enterText(find.byType(TextField).at(1), 'newpass1');
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();

      expect(gateway.confirmedPasswords, ['newpass1']);
      expect(find.text('Your password was changed. Sign in with the new password.'), findsOneWidget);
      expect(find.text('Remove other sign-in methods'), findsNothing);
    });

    testWidgets('other sign-in methods are listed and removed only by the button', (tester) async {
      final gateway = FakeActionCodeGateway(providers: const ['google.com']);
      await _pump(tester, _link(ActionMode.resetPassword), gateway);

      await tester.enterText(find.byType(TextField).at(0), _rightPassword);
      await tester.enterText(find.byType(TextField).at(1), _rightPassword);
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();

      expect(find.text('- google.com'), findsOneWidget);
      expect(find.text('If you did not add these, remove them.'), findsOneWidget);
      expect(gateway.unlinked, isEmpty);

      await tester.tap(find.text('Remove other sign-in methods'));
      await tester.pumpAndSettle();
      expect(gateway.unlinked, [
        ['google.com'],
      ]);
      expect(find.text('The other sign-in methods were removed.'), findsOneWidget);
    });

    testWidgets('an expired reset code shows the expired message', (tester) async {
      final gateway = FakeActionCodeGateway(readError: ActionCodeFailure.invalidCode);
      await _pump(tester, _link(ActionMode.resetPassword), gateway);

      expect(find.text(_expiredText), findsOneWidget);
      expect(gateway.confirmedPasswords, isEmpty);
    });
  });

  group('recoverEmail and verifyAndChangeEmail pages', () {
    testWidgets('recover needs no password and applies only on the button press', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.recoverEmail), gateway);

      expect(find.byType(TextField), findsNothing);
      expect(gateway.applied, isEmpty);

      await tester.tap(find.text('Restore email'));
      await tester.pumpAndSettle();
      expect(gateway.applied, ['code-123']);
      expect(gateway.signInAttempts, isEmpty);
      expect(find.text('Your email was restored. Sign in with it from now on.'), findsOneWidget);
      expect(
        find.text(
          "Someone else may know this account's password. Send a password reset to $_owner to change it.",
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Send password reset email'));
      await tester.pumpAndSettle();
      expect(gateway.resetEmails, [_owner]);
    });

    testWidgets('an email change link is not supported and applies nothing', (tester) async {
      final gateway = FakeActionCodeGateway();
      await _pump(tester, _link(ActionMode.verifyAndChangeEmail), gateway);

      expect(find.text('This link is not supported. Nothing was changed.'), findsOneWidget);
      expect(find.text('Confirm email change'), findsNothing);
      expect(find.text('Back to UniStay'), findsOneWidget);
      expect(gateway.applied, isEmpty);
      expect(gateway.reloads, 0);
      expect(gateway.signInAttempts, isEmpty);
    });
  });
}
