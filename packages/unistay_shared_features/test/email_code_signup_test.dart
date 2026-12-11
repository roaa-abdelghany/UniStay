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

// Signing up, through to the code screen and on, inside the real app root and the real auth guard.

final _en = lookupAppLocalizations(const Locale('en'));

class _Users extends FakeUserRepository {
  final _changes = StreamController<UserProfile?>.broadcast();
  UserProfile? current;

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
  Future<void> saveLanguage(String uid, String code) async {}
}

class _Auth extends FakeAuthRepository {
  _Auth(this.users) {
    emailVerified = false;
  }

  final _Users users;
  final _states = StreamController<String?>.broadcast();
  String? _current;
  AppFailure? signUpFailure;

  @override
  String? get currentUserId => _current;

  @override
  String? get currentEmail => _current == null ? null : 'nour@example.com';

  @override
  Stream<String?> authStateChanges() async* {
    yield _current;
    yield* _states.stream;
  }

  UserProfile _enter(UserRole role) {
    _current = 'n1';
    _states.add('n1');
    final profile = UserProfile(id: 'n1', name: 'Nour', email: 'nour@example.com', role: role);
    users.create(profile);
    return profile;
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _states.add(null);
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
    if (signUpFailure != null) throw signUpFailure!;
    final profile = _enter(role);
    // As the real one: the profile arrives while sign up is still finishing.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return profile;
  }

  @override
  Future<UserProfile> signIn({required String email, required String password, UserRole? role}) async =>
      _enter(role ?? UserRole.student);
}

class _Codes implements EmailCodeRepository {
  _Codes(this.auth);

  final _Auth auth;
  int sends = 0;
  EmailCodeSendStatus answer = EmailCodeSendStatus.sent;

  @override
  Future<EmailCodeSend> send({required String language, bool fresh = false}) async {
    sends++;
    return EmailCodeSend(answer, retryAfter: const Duration(seconds: 60));
  }

  @override
  Future<EmailCodeCheck> confirm(String code) async {
    auth.emailVerified = true;
    return const EmailCodeCheck(EmailCodeCheckStatus.verified);
  }
}

class _Chat extends UnusedChatRepository {
  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);
}

class _App {
  _App({this.withCodes = true}) {
    auth = _Auth(users);
    codes = _Codes(auth);
    services = UniStayServices(
      auth: auth,
      users: users,
      properties: FakePropertyRepository(),
      reviews: UnusedReviewRepository(),
      bookings: UnusedBookingRepository(),
      chat: _Chat(),
      notifications: UnusedNotificationRepository(),
      reports: UnusedReportRepository(),
      admin: UnusedAdminRepository(),
      devices: FakeDeviceRepository(),
      push: FakePushGateway(),
      emailCodes: withCodes ? codes : null,
    );
  }

  final bool withCodes;
  final users = _Users();
  late final _Auth auth;
  late final _Codes codes;
  late final UniStayServices services;
  late GoRouter router;

  GoRouter _build(SessionCubit session, {required UserRole? appRole, required UserRole? served}) {
    final home = served == UserRole.landlord ? '/dashboard' : '/home';
    return router = GoRouter(
      initialLocation: home,
      refreshListenable: StreamListenable(session.stream),
      redirect: (context, state) => SharedRoutes.redirect(session.state, state, home,
          role: served, returnPaths: [RegExp(r'^/property/[^/]+$')]),
      routes: [
        GoRoute(path: SharedRoutes.loading, builder: (_, __) => const Text('Loading')),
        GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
        GoRoute(path: SharedRoutes.login, builder: (_, __) => AuthScreen(mode: AuthMode.login, role: appRole)),
        GoRoute(path: SharedRoutes.signup, builder: (_, __) => AuthScreen(mode: AuthMode.signup, role: appRole)),
        GoRoute(path: SharedRoutes.legal, builder: (_, __) => const LegalScreen()),
        GoRoute(path: SharedRoutes.verifyEmail, pageBuilder: (_, s) => emailCodePage(s)),
        GoRoute(path: home, builder: (_, __) => Scaffold(body: Text('HOME ${served?.name ?? ''}'))),
        GoRoute(path: '/property/:id', builder: (_, __) => const Scaffold(body: Text('LISTING'))),
      ],
    );
  }

  Widget widget({UserRole? role}) => role == null
      ? UniStayAppRoot.multiRole(
          services: services,
          title: 'UniStay',
          roleRouters: {
            for (final r in UserRole.values) r: (session) => _build(session, appRole: null, served: r),
          },
        )
      : UniStayAppRoot(
          services: services,
          role: role,
          title: 'UniStay',
          routerBuilder: (session) => _build(session, appRole: role, served: role),
        );
}

Future<void> _frames(WidgetTester tester, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _frames(tester);
}

/// Fills in the sign-up form, from the welcome screen, and sends it.
Future<void> _signUp(WidgetTester tester, _App app, {UserRole? appRole, UserRole? pick, String? from}) async {
  tester.view.physicalSize = const Size(430, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app.widget(role: appRole));
  await _frames(tester);
  app.router.go(from ?? SharedRoutes.welcome);
  await _frames(tester);
  // As the welcome screen opens it.
  unawaited(app.router.push(from == null
      ? SharedRoutes.signup
      : SharedRoutes.carryReturn(SharedRoutes.signup, app.router.routeInformationProvider.value.uri)));
  await _frames(tester);
  // Only the combined app offers a choice.
  if (appRole == null && pick == UserRole.landlord) await _tap(tester, find.text(_en.roleLandlord).first);
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'Nour Ali');
  await tester.enterText(fields.at(1), 'nour@example.com');
  await tester.enterText(find.widgetWithText(TextField, '••••••••').first, 'secret123');
  await tester.enterText(find.widgetWithText(TextField, '••••••••').last, 'secret123');
  await _tap(tester, find.byType(Checkbox));
  await _tap(tester, find.widgetWithText(PrimaryButton, _en.authCreateAccount));
}

/// Ends the toast and the check mark's pause.
Future<void> _finish(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await _frames(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final appRole in [UserRole.student, UserRole.landlord, null]) {
    for (final pick in appRole == null ? UserRole.values : [appRole]) {
      final name = '${appRole?.name ?? 'combined'} app, ${pick.name} account';

      testWidgets('$name: signing up shows the code screen, which sends one code', (tester) async {
        final app = _App();
        await _signUp(tester, app, appRole: appRole, pick: pick);
        expect(find.byType(EmailCodeScreen), findsOneWidget);
        expect(app.codes.sends, 1);
        // The screen sends the email: no link goes out beside the code.
        expect(app.auth.verificationEmailsSent, isEmpty);
        expect(app.services.verificationEmail.secondsLeft('n1'), 0);

        await _tap(tester, find.byKey(const Key('code-later')));
        expect(find.byType(EmailCodeScreen), findsNothing);
        expect(find.text('HOME ${pick.name}'), findsOneWidget);
        expect(app.codes.sends, 1);
        await _finish(tester);
      });

      testWidgets('$name: the right code leads on to the app', (tester) async {
        final app = _App();
        await _signUp(tester, app, appRole: appRole, pick: pick);
        tester.testTextInput.updateEditingValue(const TextEditingValue(
          text: '${CodeInput.rest}123456',
          selection: TextSelection.collapsed(offset: 7),
        ));
        await _finish(tester);
        expect(find.text('HOME ${pick.name}'), findsOneWidget);
        expect(find.byType(EmailCodeScreen), findsNothing);
        await _finish(tester);
      });
    }
  }

  testWidgets('where the visitor was going is kept through the code screen', (tester) async {
    final app = _App();
    await _signUp(tester, app, appRole: UserRole.student, from: '/property/p1');
    expect(find.byType(EmailCodeScreen), findsOneWidget);
    await _tap(tester, find.byKey(const Key('code-later')));
    expect(find.text('LISTING'), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('codes that cannot be sent fall back to the link, once', (tester) async {
    final app = _App();
    app.codes.answer = EmailCodeSendStatus.unavailable;
    await _signUp(tester, app, appRole: UserRole.student);
    expect(find.text(_en.emailCodeLinkTitle), findsOneWidget);
    expect(app.auth.verificationEmailsSent, hasLength(1));
    await _tap(tester, find.byKey(const Key('code-later')));
    expect(find.text('HOME student'), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a sign up that fails stays on the form, and a later sign in skips the step', (tester) async {
    final app = _App();
    app.auth.signUpFailure = const AppFailure('taken', code: FailureCodes.emailInUse);
    await _signUp(tester, app, appRole: UserRole.student);
    expect(find.byType(EmailCodeScreen), findsNothing);
    expect(find.text(_en.failureEmailInUse), findsOneWidget);
    await app.auth.signIn(email: 'nour@example.com', password: 'x');
    await _frames(tester);
    expect(find.text('HOME student'), findsOneWidget);
    expect(app.codes.sends, 0);
    await _finish(tester);
  });

  testWidgets('without codes, sign up goes on as before', (tester) async {
    final app = _App(withCodes: false);
    await _signUp(tester, app, appRole: UserRole.student);
    expect(find.text('HOME student'), findsOneWidget);
    // Sign up itself has sent the link, so the banner waits.
    expect(app.services.verificationEmail.secondsLeft('n1'), greaterThan(0));
    await _finish(tester);
  });
}
