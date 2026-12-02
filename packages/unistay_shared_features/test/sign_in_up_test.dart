import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

// The sign-in and sign-up screens inside the real app root and the real auth guard.

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

typedef _GoogleCall = ({UserRole role, bool enforceRole, bool asks, String language});

/// The user repository: the profile exists once [create] has run.
class _Users extends FakeUserRepository {
  final _changes = StreamController<UserProfile?>.broadcast();
  UserProfile? current;
  final languageWrites = <String>[];

  void create(UserProfile profile) {
    current = profile;
    _changes.add(profile);
  }

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Future<void> saveLanguage(String uid, String code) async => languageWrites.add(code);
}

/// Records what the screens ask for, and plays Firebase's part for a Google sign-in.
class _Auth extends FakeAuthRepository {
  _Auth(this.users);

  final _Users users;
  final _states = StreamController<String?>.broadcast();
  String? _current;
  int signOutCalls = 0;

  final signInRoles = <UserRole?>[];
  final signUps = <({String name, String email, String password, UserRole role, String language})>[];
  final googleCalls = <_GoogleCall>[];

  /// What `confirmNewAccount` answered, once per time it was asked.
  final chosen = <UserRole?>[];

  /// The budgets given with each sign up, and with each new Google account.
  final budgets = <int?>[];

  AppFailure? signUpFailure;

  /// Holds a Google sign-in back until completed.
  Completer<void>? googleGate;

  @override
  Stream<String?> authStateChanges() async* {
    yield _current;
    yield* _states.stream;
  }

  void signInAs(String uid) {
    _current = uid;
    _states.add(uid);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _current = null;
    _states.add(null);
  }

  @override
  Future<UserProfile> signIn({required String email, required String password, UserRole? role}) async {
    signInRoles.add(role);
    throw const AppFailure('Incorrect email or password.', code: FailureCodes.invalidCredential);
  }

  @override
  Future<UserProfile> signUp({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    required String university,
    String language = 'en',
    int budget = UserProfile.noBudget,
  }) async {
    budgets.add(budget);
    signUps.add((name: name, email: email, password: password, role: role, language: language));
    throw signUpFailure ?? const AppFailure('An account already exists.', code: FailureCodes.emailInUse);
  }

  @override
  Future<UserProfile> signInWithGoogle({
    required UserRole role,
    required String university,
    bool enforceRole = true,
    String language = 'en',
    Future<UserRole?> Function(UserRole? role)? confirmNewAccount,
    int? Function()? budget,
  }) async {
    googleCalls.add((role: role, enforceRole: enforceRole, asks: confirmNewAccount != null, language: language));
    await googleGate?.future;
    // A first-time account: signed in to Firebase, with no profile yet.
    signInAs('g1');
    var newRole = role;
    if (confirmNewAccount != null) {
      final answer = await confirmNewAccount(enforceRole ? role : null);
      chosen.add(answer);
      if (answer == null) {
        await signOut();
        throw const AppFailure('Google sign-in was cancelled.', code: FailureCodes.googleCancelled);
      }
      if (!enforceRole) newRole = answer;
    }
    budgets.add(budget?.call());
    final profile =
        UserProfile(id: 'g1', name: 'Nour', email: 'nour@example.com', role: newRole, language: language);
    users.create(profile);
    return profile;
  }
}

class _EmptyChat extends UnusedChatRepository {
  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);
}

class _App {
  _App() {
    auth = _Auth(users);
  }

  final users = _Users();
  late final _Auth auth;
  late GoRouter router;

  UniStayServices get services => UniStayServices(
        auth: auth,
        users: users,
        properties: FakePropertyRepository(),
        reviews: UnusedReviewRepository(),
        bookings: UnusedBookingRepository(),
        chat: _EmptyChat(),
        notifications: UnusedNotificationRepository(),
        reports: UnusedReportRepository(),
        admin: UnusedAdminRepository(),
        devices: FakeDeviceRepository(),
        push: FakePushGateway(),
      );

  GoRouter _build(SessionCubit session, {required UserRole? appRole}) {
    return router = GoRouter(
      initialLocation: '/home',
      refreshListenable: StreamListenable(session.stream),
      redirect: (context, state) => SharedRoutes.redirect(session.state, state, '/home'),
      routes: [
        GoRoute(path: SharedRoutes.loading, builder: (_, __) => const Text('Loading')),
        GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
        GoRoute(path: SharedRoutes.login, builder: (_, __) => AuthScreen(mode: AuthMode.login, role: appRole)),
        GoRoute(path: SharedRoutes.signup, builder: (_, __) => AuthScreen(mode: AuthMode.signup, role: appRole)),
        GoRoute(path: SharedRoutes.legal, builder: (_, __) => const LegalScreen()),
        GoRoute(
          path: '/home',
          builder: (context, __) => Scaffold(
            body: Text('${session.state.profile?.role.name} ${context.l10n.navHome}'),
          ),
        ),
      ],
    );
  }

  /// A single-role app for [role], or the combined app when it is null.
  Widget widget({UserRole? role}) => role == null
      ? UniStayAppRoot.multiRole(
          services: services,
          title: 'UniStay',
          roleRouters: {
            for (final r in UserRole.values) r: (session) => _build(session, appRole: null),
          },
        )
      : UniStayAppRoot(
          services: services,
          role: role,
          title: 'UniStay',
          routerBuilder: (session) => _build(session, appRole: role),
        );
}

/// Pumps frames without waiting for animations to end: a busy button spins for as long as it is busy.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_App> _open(
  WidgetTester tester, {
  UserRole? role,
  String start = SharedRoutes.login,
  Map<String, Object> saved = const {},
  Size size = const Size(360, 780),
}) async {
  SharedPreferences.setMockInitialValues(saved);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = _App();
  await tester.pumpWidget(app.widget(role: role));
  await _frames(tester);
  // The visitor is signed out, so the app is on the welcome screen; open the screen under test from there.
  app.router.push(start);
  await _frames(tester);
  return app;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _frames(tester);
}

/// The button labelled [label] (the sign-up title repeats the button's text).
Finder _button(String label) => find.widgetWithText(PrimaryButton, label);

Finder _field(int index) => find.byType(TextFormField).at(index);

String _text(WidgetTester tester, int index) => tester
    .widget<TextField>(find.descendant(of: _field(index), matching: find.byType(TextField)))
    .controller!
    .text;

bool _termsTicked(WidgetTester tester) => tester.widget<Checkbox>(find.byType(Checkbox)).value!;

/// Fills the sign-up form: name, email, password, confirmation.
Future<void> _fillSignUp(WidgetTester tester, {String confirm = 'secret123'}) async {
  await tester.enterText(_field(0), 'Nour Ali');
  await tester.enterText(_field(1), 'nour@example.com');
  await tester.enterText(_field(2), 'secret123');
  await tester.enterText(_field(3), confirm);
}

/// Lets a toast's timer finish.
Future<void> _finishToasts(WidgetTester tester) => tester.pump(const Duration(seconds: 4));

void main() {
  group('role tabs are on sign up only', () {
    for (final role in <UserRole?>[null, ...UserRole.values]) {
      testWidgets('sign in has none (app role: ${role?.name ?? 'combined'})', (tester) async {
        await _open(tester, role: role);

        expect(find.byType(SegmentedTabs<UserRole>), findsNothing);
        expect(find.text('Student'), findsNothing);
        expect(find.text('Landlord'), findsNothing);
        expect(find.textContaining(' account'), findsOneWidget, reason: 'only "Don\'t have an account?"');
        expect(find.text('Continue with Google'), findsOneWidget);
        expect(find.textContaining('Continue with Google ('), findsNothing);
      });
    }

    testWidgets('combined sign up offers both roles and names the chosen one on the Google button', (tester) async {
      await _open(tester, start: SharedRoutes.signup);

      expect(find.byType(SegmentedTabs<UserRole>), findsOneWidget);
      expect(find.text('Continue with Google (Student)'), findsOneWidget);

      await _tap(tester, find.text('Landlord'));

      expect(find.text('Continue with Google (Landlord)'), findsOneWidget);
    });

    testWidgets('moving from sign up to sign in drops the tabs', (tester) async {
      await _open(tester, start: SharedRoutes.signup);

      await _tap(tester, find.text('Sign In'));

      expect(find.byType(SegmentedTabs<UserRole>), findsNothing);
    });
  });

  group('the role passed to the repository', () {
    for (final role in UserRole.values) {
      testWidgets('the ${role.name} app signs in with its own role', (tester) async {
        final app = await _open(tester, role: role);
        await tester.enterText(_field(0), 'nour@example.com');
        await tester.enterText(_field(1), 'secret123');

        await _tap(tester, _button('Sign In'));

        expect(app.auth.signInRoles, [role]);
      });

      testWidgets('Google sign in on the ${role.name} app enforces its role', (tester) async {
        final app = await _open(tester, role: role);

        await _tap(tester, find.text('Continue with Google'));

        expect(app.auth.googleCalls, [(role: role, enforceRole: true, asks: true, language: 'en')]);
        // The question for a new account offers no role.
        expect(find.text(_en.authChooseRoleTitle), findsNothing);
        await _tap(tester, find.text('Cancel'));
      });

      testWidgets('the ${role.name} app signs up with its own role', (tester) async {
        final app = await _open(tester, role: role, start: SharedRoutes.signup);
        await _fillSignUp(tester);
        await _tap(tester, find.byType(Checkbox));

        await _tap(tester, _button('Create Account'));

        expect(app.auth.signUps.single.role, role);
      });

      testWidgets('Google sign up on the ${role.name} app enforces its role', (tester) async {
        final app = await _open(tester, role: role, start: SharedRoutes.signup);
        await _tap(tester, find.byType(Checkbox));

        await _tap(tester, find.textContaining('Continue with Google ('));

        // The form's checkbox was the agreement: nothing more is asked.
        expect(app.auth.googleCalls, [(role: role, enforceRole: true, asks: false, language: 'en')]);
        expect(find.byType(Dialog), findsNothing);
        await _finishToasts(tester);
      });
    }

    testWidgets('combined sign in accepts either role', (tester) async {
      final app = await _open(tester);
      await tester.enterText(_field(0), 'nour@example.com');
      await tester.enterText(_field(1), 'secret123');

      await _tap(tester, _button('Sign In'));

      expect(app.auth.signInRoles, [null]);
    });

    testWidgets('combined sign up uses the chosen tab, for the form and for Google', (tester) async {
      final app = await _open(tester, start: SharedRoutes.signup);
      await _tap(tester, find.text('Landlord'));
      await _fillSignUp(tester);
      await _tap(tester, find.byType(Checkbox));
      await _tap(tester, _button('Create Account'));

      await _tap(tester, find.textContaining('Continue with Google ('));

      expect(app.auth.signUps.single.role, UserRole.landlord);
      expect(app.auth.googleCalls,
          [(role: UserRole.landlord, enforceRole: false, asks: false, language: 'en')]);
      expect(find.text(_en.authChooseRoleTitle), findsNothing);
      await _finishToasts(tester);
    });
  });

  group('a first-time Google account on the combined app', () {
    for (final role in UserRole.values) {
      testWidgets('is asked for its role first; choosing ${role.name} creates that account', (tester) async {
        final app = await _open(tester);

        await _tap(tester, find.text('Continue with Google'));

        expect(find.text(_en.authChooseRoleTitle), findsOneWidget);
        expect(app.users.current, isNull);

        // Longer than the session waits for a missing profile.
        await tester.pump(const Duration(seconds: 30));
        expect(app.auth.signOutCalls, 0);
        expect(find.text(_en.authChooseRoleTitle), findsOneWidget);

        // Without the terms a choice creates nothing.
        await _tap(tester, find.text(role == UserRole.student ? 'Student' : 'Landlord'));
        expect(find.text(_en.authTermsRequired), findsOneWidget);
        expect(app.auth.chosen, isEmpty);
        expect(app.users.current, isNull);

        await _tap(tester, find.byType(Checkbox));
        expect(find.text(_en.authTermsRequired), findsNothing);
        await _tap(tester, find.text(role == UserRole.student ? 'Student' : 'Landlord'));

        expect(app.auth.chosen, [role]);
        expect(app.users.current?.role, role);
        expect(find.text('${role.name} Home'), findsOneWidget);
        await _finishToasts(tester);
      });
    }

    testWidgets('cancelling signs out and creates nothing', (tester) async {
      final app = await _open(tester);
      await _tap(tester, find.text('Continue with Google'));

      await _tap(tester, find.text('Cancel'));

      expect(app.auth.chosen, [null]);
      expect(app.auth.signOutCalls, 1);
      expect(app.users.current, isNull);
      expect(find.text(_en.failureGoogleCancelled), findsOneWidget);
      expect(find.text(_en.authWelcomeBackTitle), findsOneWidget);
    });

    testWidgets('the system back button cancels too, and tapping outside does nothing', (tester) async {
      final app = await _open(tester);
      await _tap(tester, find.text('Continue with Google'));

      await tester.tapAt(const Offset(5, 5));
      await _frames(tester);
      expect(find.text(_en.authChooseRoleTitle), findsOneWidget);

      await tester.binding.handlePopRoute();
      await _frames(tester);

      expect(app.auth.chosen, [null]);
      expect(app.users.current, isNull);
    });

    testWidgets('leaving the screen before the answer arrives creates nothing', (tester) async {
      final app = await _open(tester);
      app.auth.googleGate = Completer<void>();
      await _tap(tester, find.text('Continue with Google'));

      await _tap(tester, find.text('Sign Up'));
      app.auth.googleGate!.complete();
      await _frames(tester);

      expect(app.auth.chosen, [null]);
      expect(app.users.current, isNull);
      expect(find.text(_en.authChooseRoleTitle), findsNothing);
    });
  });

  group('a first-time Google account on a single-role app', () {
    for (final role in UserRole.values) {
      group('(${role.name})', () {
        Future<_App> ask(WidgetTester tester) async {
          final app = await _open(tester, role: role);
          await _tap(tester, find.text('Continue with Google'));
          expect(find.text(_en.authNewAccountTitle), findsOneWidget);
          return app;
        }

        testWidgets('is created only once the terms are accepted', (tester) async {
          final app = await ask(tester);

          expect(find.text(_en.authNewAccountBody(role == UserRole.student ? 'Student' : 'Landlord')), findsOneWidget);
          expect(_termsTicked(tester), isFalse);
          expect(app.users.current, isNull);

          // Longer than the session waits for a missing profile.
          await tester.pump(const Duration(seconds: 30));
          expect(app.auth.signOutCalls, 0);

          await _tap(tester, _button(_en.authCreateAccount));
          expect(find.text(_en.authTermsRequired), findsOneWidget);
          expect(app.auth.chosen, isEmpty);
          expect(app.users.current, isNull);

          await _tap(tester, find.byType(Checkbox));
          expect(find.text(_en.authTermsRequired), findsNothing);
          await _tap(tester, _button(_en.authCreateAccount));

          expect(app.auth.chosen, [role]);
          expect(app.users.current?.role, role);
          expect(find.text('${role.name} Home'), findsOneWidget);
          await _finishToasts(tester);
        });

        testWidgets('cancelling signs out and creates nothing, even with the box ticked', (tester) async {
          final app = await ask(tester);
          await _tap(tester, find.byType(Checkbox));

          await _tap(tester, find.text('Cancel'));

          expect(app.auth.chosen, [null]);
          expect(app.auth.signOutCalls, 1);
          expect(app.users.current, isNull);
          expect(find.text(_en.failureGoogleCancelled), findsOneWidget);
          expect(find.text(_en.authWelcomeBackTitle), findsOneWidget);
        });

        testWidgets('the system back button cancels too, and tapping outside does nothing', (tester) async {
          final app = await ask(tester);

          await tester.tapAt(const Offset(5, 5));
          await _frames(tester);
          expect(find.text(_en.authNewAccountTitle), findsOneWidget);

          await tester.binding.handlePopRoute();
          await _frames(tester);

          expect(app.auth.chosen, [null]);
          expect(app.users.current, isNull);
        });

        testWidgets('leaving the screen before the question creates nothing', (tester) async {
          final app = await _open(tester, role: role);
          app.auth.googleGate = Completer<void>();
          await _tap(tester, find.text('Continue with Google'));

          await _tap(tester, find.text('Sign Up'));
          app.auth.googleGate!.complete();
          await _frames(tester);

          expect(app.auth.chosen, [null]);
          expect(app.users.current, isNull);
          expect(find.byType(Dialog), findsNothing);
        });
      });
    }
  });

  group('the legal link on the new-account step', () {
    for (final role in <UserRole?>[null, ...UserRole.values]) {
      testWidgets('opens the legal screen and comes back to the question (${role?.name ?? 'combined'})',
          (tester) async {
        final app = await _open(tester, role: role);
        await _tap(tester, find.text('Continue with Google'));
        await _tap(tester, find.byType(Checkbox));

        await _tap(tester, find.text(_en.profileTermsPrivacy));

        expect(find.byType(LegalScreen), findsOneWidget);
        expect(find.text(_en.legalTermsHeading1).hitTestable(), findsOneWidget, reason: 'above the dialog');
        // Reading takes as long as it takes.
        await tester.pump(const Duration(seconds: 30));
        expect(app.auth.signOutCalls, 0);

        await _tap(tester, find.byTooltip('Back'));

        expect(find.byType(LegalScreen), findsNothing);
        expect(find.byType(Dialog), findsOneWidget);
        expect(_termsTicked(tester), isTrue);
        expect(app.auth.chosen, isEmpty);

        // The system back button closes the terms only.
        await _tap(tester, find.text(_en.profileTermsPrivacy));
        await tester.binding.handlePopRoute();
        await _frames(tester);

        expect(find.byType(LegalScreen), findsNothing);
        expect(find.byType(Dialog), findsOneWidget);
        expect(app.auth.chosen, isEmpty);
        await _tap(tester, find.text('Cancel'));
        expect(app.users.current, isNull);
      });
    }
  });

  group('language toggle', () {
    testWidgets('sits at the top end of sign in, on the other side in Arabic', (tester) async {
      await _open(tester);
      final toggle = find.byType(LanguageToggleButton);
      final back = find.byTooltip('Back');
      expect(tester.getCenter(toggle).dx, greaterThan(180));
      expect(tester.getCenter(toggle).dy, closeTo(tester.getCenter(back).dy, 8));

      await _tap(tester, find.text('العربية'));

      expect(tester.getCenter(toggle).dx, lessThan(180));
      expect(find.text('English'), findsOneWidget);
      expect(find.text(_ar.authWelcomeBackTitle), findsOneWidget);
    });

    testWidgets('keeps everything typed and chosen on sign up, and rewords the shown error', (tester) async {
      final app = await _open(tester, start: SharedRoutes.signup);
      await _tap(tester, find.text('Landlord'));
      await _fillSignUp(tester, confirm: 'secret124');
      await _tap(tester, find.byType(Checkbox));
      await _tap(tester, _button('Create Account'));
      expect(find.text(_en.authPasswordMismatch), findsOneWidget);

      await _tap(tester, find.text('العربية'));

      expect(find.text(_ar.authPasswordMismatch), findsOneWidget);
      expect(find.text(_en.authPasswordMismatch), findsNothing);
      expect([for (var i = 0; i < 4; i++) _text(tester, i)],
          ['Nour Ali', 'nour@example.com', 'secret123', 'secret124']);
      expect(_termsTicked(tester), isTrue);
      expect(find.text(_ar.authContinueGoogle(_ar.roleLandlord)), findsOneWidget);

      await tester.enterText(_field(3), 'secret123');
      await _tap(tester, _button(_ar.authCreateAccount));

      expect(app.auth.signUps.single.role, UserRole.landlord);
      expect(app.auth.signUps.single.language, 'ar');
    });

    testWidgets('rewords a failure from the server', (tester) async {
      final app = await _open(tester);
      await tester.enterText(_field(0), 'nour@example.com');
      await tester.enterText(_field(1), 'secret123');
      await _tap(tester, _button('Sign In'));
      expect(find.text(_en.failureInvalidCredential), findsOneWidget);

      await _tap(tester, find.text('العربية'));

      expect(find.text(_ar.failureInvalidCredential), findsOneWidget);
      expect(_text(tester, 0), 'nour@example.com');
      expect(_text(tester, 1), 'secret123');
      expect(app.auth.signInRoles, hasLength(1));
    });
  });

  group('the language after sign in', () {
    const arabicProfile = UserProfile(
        id: 'u1', name: 'Nour', email: 'nour@example.com', role: UserRole.student, language: 'ar');

    Future<void> signIn(WidgetTester tester, _App app) async {
      app.users.current = arabicProfile;
      app.auth.signInAs('u1');
      await _frames(tester);
    }

    testWidgets('a device with no saved language adopts the profile\'s, and keeps it', (tester) async {
      final app = await _open(tester, role: UserRole.student);

      await signIn(tester, app);

      expect(find.text('student ${_ar.navHome}'), findsOneWidget);
      expect(app.users.languageWrites, isEmpty);

      await app.auth.signOut();
      await _frames(tester);
      // A new start of the app on the same device.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_App().widget(role: UserRole.student));
      await _frames(tester);
      expect(find.text(_ar.welcomeGetStarted), findsOneWidget);
    });

    testWidgets('an explicit choice on the device wins and is saved to the profile', (tester) async {
      final app = await _open(tester, role: UserRole.student, saved: {'unistay_language': 'en'});

      await signIn(tester, app);

      expect(find.text('student ${_en.navHome}'), findsOneWidget);
      expect(app.users.languageWrites, contains('en'));
      expect(app.users.languageWrites, isNot(contains('ar')));
    });

    testWidgets('a choice made on the sign-in screen counts as explicit', (tester) async {
      final app = await _open(tester, role: UserRole.student);
      await _tap(tester, find.text('العربية'));
      await _tap(tester, find.text('English'));

      await signIn(tester, app);

      expect(find.text('student ${_en.navHome}'), findsOneWidget);
      expect(app.users.languageWrites, contains('en'));
    });
  });

  group('the monthly budget', () {
    Finder budgetField() => find.descendant(of: find.byKey(const Key('budget')), matching: find.byType(TextFormField));

    Future<_App> fill(WidgetTester tester, {String? budget, UserRole? role}) async {
      final app = await _open(tester, role: role, start: SharedRoutes.signup);
      await _fillSignUp(tester);
      if (budget != null) {
        await tester.ensureVisible(budgetField());
        await tester.enterText(budgetField(), budget);
        await _frames(tester);
      }
      await _tap(tester, find.byType(Checkbox));
      return app;
    }

    for (final (typed, saved) in [(null, UserProfile.noBudget), ('3500', 3500), ('٤٠٠٠', 4000)]) {
      testWidgets('a student signs up with ${typed ?? 'none'}', (tester) async {
        final app = await fill(tester, budget: typed);

        await _tap(tester, _button('Create Account'));

        expect(app.auth.budgets, [saved]);
        await _finishToasts(tester);
      });
    }

    testWidgets('one outside the range is refused, for the form and for Google', (tester) async {
      final app = await fill(tester, budget: '500');

      await _tap(tester, _button('Create Account'));
      expect(find.text(_en.profileBudgetInvalid), findsOneWidget);
      await _tap(tester, find.textContaining('Continue with Google ('));

      expect(app.auth.signUps, isEmpty);
      expect(app.auth.googleCalls, isEmpty);
    });

    testWidgets('is passed on by Google sign up', (tester) async {
      final app = await fill(tester, budget: '3000');

      await _tap(tester, find.textContaining('Continue with Google ('));

      expect(app.auth.budgets, [3000]);
      await _finishToasts(tester);
    });

    testWidgets('is not asked of a landlord', (tester) async {
      await _open(tester, role: UserRole.landlord, start: SharedRoutes.signup);

      expect(find.byKey(const Key('budget')), findsNothing);
    });

    testWidgets('can be given before a new Google account is created from sign in', (tester) async {
      final app = await _open(tester, role: UserRole.student);
      await _tap(tester, find.text('Continue with Google'));

      await tester.ensureVisible(budgetField());
      await tester.enterText(budgetField(), '99');
      await _frames(tester);
      await _tap(tester, find.byType(Checkbox));
      await _tap(tester, _button('Create Account'));
      expect(find.text(_en.profileBudgetInvalid), findsOneWidget);
      expect(app.auth.chosen, isEmpty);

      await tester.ensureVisible(budgetField());
      await tester.enterText(budgetField(), '4500');
      await _frames(tester);
      await _tap(tester, _button('Create Account'));

      expect(app.auth.budgets, [4500]);
      await _finishToasts(tester);
    });
  });

  group('confirm password and terms', () {
    testWidgets('sign in has neither', (tester) async {
      await _open(tester);

      expect(find.text(_en.authConfirmPassword), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(TextFormField), findsNWidgets(2));
    });

    testWidgets('different passwords are refused before the repository is called', (tester) async {
      final app = await _open(tester, start: SharedRoutes.signup);
      await _fillSignUp(tester, confirm: 'secret12');
      await _tap(tester, find.byType(Checkbox));

      await _tap(tester, _button('Create Account'));

      expect(find.text(_en.authPasswordMismatch), findsOneWidget);
      expect(app.auth.signUps, isEmpty);
    });

    testWidgets('the terms must be accepted, for the form and for Google', (tester) async {
      final app = await _open(tester, start: SharedRoutes.signup);
      await _fillSignUp(tester);

      await _tap(tester, _button('Create Account'));
      expect(find.text(_en.authTermsRequired), findsOneWidget);

      await _tap(tester, find.byType(Checkbox));
      expect(find.text(_en.authTermsRequired), findsNothing);
      await _tap(tester, find.byType(Checkbox));
      await _tap(tester, find.textContaining('Continue with Google ('));

      expect(find.text(_en.authTermsRequired), findsOneWidget);
      expect(app.auth.signUps, isEmpty);
      expect(app.auth.googleCalls, isEmpty);
    });

    testWidgets('with both in order the account is created', (tester) async {
      final app = await _open(tester, start: SharedRoutes.signup);
      await _fillSignUp(tester);
      await _tap(tester, find.text(_en.authAgreePrefix));
      expect(_termsTicked(tester), isTrue);

      await _tap(tester, _button('Create Account'));

      expect(app.auth.signUps.single,
          (name: 'Nour Ali', email: 'nour@example.com', password: 'secret123', role: UserRole.student, language: 'en'));
    });

    testWidgets('"next" on the password moves to the confirmation, "done" there submits', (tester) async {
      final app = await _open(tester, start: SharedRoutes.signup);
      await _fillSignUp(tester);
      await _tap(tester, find.byType(Checkbox));
      await tester.ensureVisible(_field(2));
      await tester.tap(_field(2));
      await tester.pump();

      await tester.testTextInput.receiveAction(TextInputAction.next);
      await _frames(tester);

      final confirm = tester.widget<EditableText>(find.descendant(of: _field(3), matching: find.byType(EditableText)));
      expect(confirm.focusNode.hasFocus, isTrue);
      expect(app.auth.signUps, isEmpty);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _frames(tester);

      expect(app.auth.signUps, hasLength(1));
    });

    for (final role in <UserRole?>[null, ...UserRole.values]) {
      testWidgets('the link opens the legal screen and back keeps the form (${role?.name ?? 'combined'})',
          (tester) async {
        await _open(tester, role: role, start: SharedRoutes.signup);
        await _fillSignUp(tester);
        await _tap(tester, find.byType(Checkbox));

        await _tap(tester, find.text(_en.profileTermsPrivacy));

        expect(find.byType(LegalScreen), findsOneWidget);
        expect(find.text(_en.legalTermsHeading1), findsOneWidget);

        await _tap(tester, find.byTooltip('Back'));

        expect(find.byType(LegalScreen), findsNothing);
        expect(_text(tester, 0), 'Nour Ali');
        expect(_text(tester, 3), 'secret123');
        expect(_termsTicked(tester), isTrue);
      });
    }
  });

  group('at 360 px', () {
    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final saved = <String, Object>{'unistay_language': language, 'unistay_dark_mode': dark};
        final name = '$language, ${dark ? 'dark' : 'light'}';

        testWidgets('sign in and the role dialog fit ($name)', (tester) async {
          final l = language == 'ar' ? _ar : _en;
          await _open(tester, saved: saved, size: const Size(360, 640));
          await _tap(tester, _button(l.authSignIn)); // with the error shown
          expect(tester.takeException(), isNull);

          await _tap(tester, find.text(l.authContinueGooglePlain));

          expect(find.text(l.authChooseRoleTitle), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _tap(tester, find.text(l.roleLandlord)); // with the terms error shown
          expect(find.text(l.authTermsRequired), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _tap(tester, find.text(l.commonCancel));
          expect(tester.takeException(), isNull);
        });

        testWidgets('the new-account step of a single-role app fits ($name, large text)', (tester) async {
          final l = language == 'ar' ? _ar : _en;
          final app = await _open(tester, role: UserRole.landlord, saved: saved, size: const Size(360, 640));
          // Beyond this the test font, far wider than the app's, overflows the sign-in screen behind.
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _frames(tester);
          await _tap(tester, find.text(l.authContinueGooglePlain));

          expect(find.text(l.authNewAccountTitle), findsOneWidget);
          await _tap(tester, _button(l.authCreateAccount)); // with the terms error shown
          expect(find.text(l.authTermsRequired), findsOneWidget);
          await _tap(tester, find.text(l.commonCancel));
          expect(app.users.current, isNull);
          expect(tester.takeException(), isNull);
        });

        for (final role in <UserRole?>[null, UserRole.landlord]) {
          testWidgets('sign up fits ($name, ${role?.name ?? 'combined'})', (tester) async {
            final l = language == 'ar' ? _ar : _en;
            await _open(tester, role: role, start: SharedRoutes.signup, saved: saved, size: const Size(360, 640));

            await _tap(tester, _button(l.authCreateAccount));
            await tester.ensureVisible(find.text(l.authSignIn));
            await _frames(tester);

            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
