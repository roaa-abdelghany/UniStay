// Each way the app can start, with its animated start: cold starts, a tapped notification, a shared
// listing link, an email action link and the setup message.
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

const _student = UserProfile(id: 's1', name: 'Salma', email: 'salma@student.test', role: UserRole.student);

const _push = PushTarget(kind: PushKind.inbox, uid: 's1');

/// Auth that reports nothing until the test says who is signed in.
class _Auth extends FakeAuthRepository {
  final _states = StreamController<String?>.broadcast();
  String? _current;
  bool _known = false;

  @override
  Stream<String?> authStateChanges() async* {
    if (_known) yield _current;
    yield* _states.stream;
  }

  @override
  String? get currentUserId => _current;

  void answer(String? uid) {
    _known = true;
    _current = uid;
    _states.add(uid);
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

class _EmptyNotifications extends UnusedNotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);
}

/// The real auth guard and welcome screen, with stand-ins for the other screens.
GoRouter _router(SessionCubit session) => GoRouter(
      initialLocation: '/home',
      refreshListenable: StreamListenable(session.stream),
      redirect: (context, state) => SharedRoutes.redirect(session.state, state, '/home',
          role: UserRole.student, returnPaths: [RegExp(r'^/(open|property/[^/]+)$')]),
      routes: [
        GoRoute(path: SharedRoutes.loading, builder: (_, __) => const LoadingScreen()),
        GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
        GoRoute(path: '/home', builder: (_, __) => const Scaffold(body: Text('Student home'))),
        GoRoute(path: '/property/:id', builder: (_, s) => Scaffold(body: Text('Listing ${s.pathParameters['id']}'))),
        GoRoute(
            path: PushTarget.path,
            builder: (_, s) => Scaffold(body: Text('Notification ${s.uri.queryParameters['kind']}'))),
      ],
    );

class _App {
  final auth = _Auth();
  final push = FakePushGateway();

  Widget build({SplashBrand? splash = SplashBrand.student}) => UniStayAppRoot.multiRole(
        services: UniStayServices(
          auth: auth,
          users: FakeUserRepository(profile: _student),
          properties: FakePropertyRepository(),
          reviews: UnusedReviewRepository(),
          bookings: UnusedBookingRepository(),
          chat: _EmptyChat(),
          notifications: _EmptyNotifications(),
          reports: UnusedReportRepository(),
          admin: UnusedAdminRepository(),
          devices: FakeDeviceRepository(),
          push: push,
        ),
        title: 'UniStay',
        splash: splash,
        roleRouters: const {UserRole.student: _router},
      );
}

const _mark = ValueKey('splash-mark');

bool _splashShowing(WidgetTester tester) => find.byKey(_mark).evaluate().isNotEmpty;

Future<void> _run(WidgetTester tester, int milliseconds) async {
  for (var left = milliseconds; left > 0; left -= 16) {
    await tester.pump(Duration(milliseconds: left < 16 ? left : 16));
  }
}

Future<_App> _start(WidgetTester tester, {String route = '/', SplashBrand? splash = SplashBrand.student}) async {
  SharedPreferences.setMockInitialValues({});
  tester.platformDispatcher.defaultRouteNameTestValue = route;
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
  tester.view.physicalSize = const Size(390, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = _App();
  addTearDown(app.auth._states.close);
  addTearDown(app.push.tapped.close);
  await tester.pumpWidget(app.build(splash: splash));
  await tester.pump();
  return app;
}

void main() {
  test('a listing or a notification is a link; the front door is not', () {
    for (final route in ['/property/p1', '/property/p1/reviews', '/open?kind=inbox&uid=s1']) {
      expect(SharedRoutes.isLinkStart(route), isTrue, reason: route);
    }
    for (final route in ['/', '', '/home', '/welcome', '/search', '/loading', '/properties', '/opening']) {
      expect(SharedRoutes.isLinkStart(route), isFalse, reason: route);
    }
  });

  testWidgets('a cold start while signed out ends on the welcome screen, the logo in its place', (tester) async {
    final app = await _start(tester);
    app.auth.answer(null);
    await _run(tester, 1900);
    expect(_splashShowing(tester), isTrue, reason: 'the sequence is finished although the app is ready');

    await _run(tester, 200 + LaunchSplash.travel.inMilliseconds + 80);
    expect(_splashShowing(tester), isFalse);
    expect(find.text('Get Started'), findsOneWidget);
    expect(
        tester
            .widget<Opacity>(find.ancestor(of: find.byType(UniStayLogo), matching: find.byType(Opacity)).first)
            .opacity,
        1);
    // It can be used.
    await tester.pumpAndSettle();
  });

  testWidgets('a cold start while signed in ends on home', (tester) async {
    final app = await _start(tester);
    app.auth.answer(_student.id);
    await _run(tester, 2100 + LaunchSplash.fade.inMilliseconds + 80);
    expect(_splashShowing(tester), isFalse);
    expect(find.text('Student home'), findsOneWidget);
  });

  testWidgets('a slow start keeps the splash until the account is known', (tester) async {
    final app = await _start(tester);
    await _run(tester, 4000);
    expect(_splashShowing(tester), isTrue);

    app.auth.answer(_student.id);
    await _run(tester, LaunchSplash.fade.inMilliseconds + 120);
    expect(_splashShowing(tester), isFalse);
    expect(find.text('Student home'), findsOneWidget);
  });

  testWidgets('it does not come back on navigation, signing out or signing in again', (tester) async {
    final app = await _start(tester);
    app.auth.answer(_student.id);
    await tester.pumpAndSettle();
    expect(_splashShowing(tester), isFalse);

    // The combined app swaps routers here.
    for (final uid in [null, _student.id, null]) {
      app.auth.answer(uid);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_splashShowing(tester), isFalse);
      await tester.pumpAndSettle();
      expect(_splashShowing(tester), isFalse);
    }
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('a tapped notification that starts the app is not kept waiting', (tester) async {
    final app = await _start(tester);
    app.push.tapped.add(_push);
    await _run(tester, 100);
    app.auth.answer(_student.id);
    await _run(tester, LaunchSplash.hurriedFade.inMilliseconds + 150);

    expect(_splashShowing(tester), isFalse);
    expect(find.text('Notification inbox'), findsOneWidget);
  });

  testWidgets('a notification tapped while signed out is kept, behind a splash that leaves at once',
      (tester) async {
    final app = await _start(tester);
    app.push.tapped.add(_push);
    await _run(tester, 100);
    app.auth.answer(null);
    await _run(tester, LaunchSplash.hurriedFade.inMilliseconds + 150);
    expect(_splashShowing(tester), isFalse);
    expect(find.text('Get Started'), findsOneWidget);

    app.auth.answer(_student.id);
    await tester.pumpAndSettle();
    expect(find.text('Notification inbox'), findsOneWidget);
  });

  for (final signedOutFirst in [false, true]) {
    testWidgets(
        'a notification tapped in the same moment as the sign-in is opened'
        '${signedOutFirst ? ', after being signed out' : ' at start'}', (tester) async {
      final app = await _start(tester);
      await _run(tester, 100);
      if (signedOutFirst) {
        app.auth.answer(null);
        await tester.pumpAndSettle();
      }
      app.push.tapped.add(_push);
      // Both arrive without a frame between them.
      await tester.idle();
      app.auth.answer(_student.id);
      await tester.idle();
      await tester.pumpAndSettle();
      expect(find.text('Notification inbox'), findsOneWidget);
    });
  }

  testWidgets('a shared listing link starts straight on the listing, with no splash', (tester) async {
    final app = await _start(tester, route: '/property/p7');
    expect(find.byType(LaunchSplash), findsNothing);
    app.auth.answer(_student.id);
    await tester.pumpAndSettle();
    expect(find.text('Listing p7'), findsOneWidget);
  });

  testWidgets('a shared listing opened while signed out opens after sign-in, with no splash', (tester) async {
    final app = await _start(tester, route: '/property/p7');
    app.auth.answer(null);
    await tester.pumpAndSettle();
    expect(find.byType(LaunchSplash), findsNothing);
    expect(find.text('Get Started'), findsOneWidget);

    app.auth.answer(_student.id);
    await tester.pumpAndSettle();
    expect(find.text('Listing p7'), findsOneWidget);
  });

  testWidgets("a web notification's address starts with no splash", (tester) async {
    final app = await _start(tester, route: _push.location);
    expect(find.byType(LaunchSplash), findsNothing);
    app.auth.answer(_student.id);
    await tester.pumpAndSettle();
    expect(find.text('Notification inbox'), findsOneWidget);
  });

  testWidgets('a web reload on an ordinary page has the splash', (tester) async {
    final app = await _start(tester, route: '/home');
    expect(_splashShowing(tester), isTrue);
    app.auth.answer(_student.id);
    await tester.pumpAndSettle();
    expect(find.text('Student home'), findsOneWidget);
  });

  testWidgets('an app that asks for no splash has none', (tester) async {
    final app = await _start(tester, splash: null);
    expect(find.byType(LaunchSplash), findsNothing);
    app.auth.answer(null);
    await tester.pumpAndSettle();
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('an email action link and the setup message have no splash', (tester) async {
    await tester.pumpWidget(const FirebaseNotSetUpApp(appFolder: 'apps/student_mobile'));
    await tester.pump();
    expect(find.byType(LaunchSplash), findsNothing);
    expect(find.byType(Scaffold), findsOneWidget);

    await tester.pumpWidget(ActionLinkApp(
      key: UniqueKey(),
      link: const ActionLink(mode: ActionMode.resetPassword, oobCode: 'code'),
      gateway: _PendingGateway(),
    ));
    await tester.pump();
    expect(find.byType(LaunchSplash), findsNothing);
    expect(find.byType(ActionLinkPage), findsOneWidget);
  });
}

/// An email link whose code is still being checked.
class _PendingGateway implements ActionCodeGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => Completer<Never>().future;
}
