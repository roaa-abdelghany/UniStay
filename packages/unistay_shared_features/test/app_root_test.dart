import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _landlord = UserProfile(
  id: 'l1',
  name: 'Karim Mansour',
  email: 'karim@homes.test',
  role: UserRole.landlord,
);

/// Auth whose state the test drives: [signOut] reports signed-out the way Firebase does.
class _ControlledAuth extends FakeAuthRepository {
  _ControlledAuth({required String uid}) : super(uid: uid) {
    _current = uid;
  }

  final _states = StreamController<String?>.broadcast();
  String? _current;

  @override
  Stream<String?> authStateChanges() async* {
    yield _current;
    yield* _states.stream;
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _states.add(null);
  }

  void signInAs(String uid) {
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

/// A small stand-in router per role: the real auth guard, plus screens that name their role.
GoRouter _router(SessionCubit session, UserRole role) => GoRouter(
      initialLocation: '/home',
      refreshListenable: StreamListenable(session.stream),
      redirect: (context, state) => SharedRoutes.redirect(session.state, state, '/home',
          role: role, returnPaths: [RegExp(r'^/listing$')]),
      routes: [
        GoRoute(path: '/listing', builder: (_, __) => const Text('The shared listing')),
        GoRoute(path: SharedRoutes.loading, builder: (_, __) => const Text('Loading')),
        GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const Text('Welcome to UniStay')),
        GoRoute(path: SharedRoutes.signup, builder: (_, __) => const Text('Create your account')),
        GoRoute(path: '/home', builder: (_, __) => Text('${role.name} home')),
      ],
    );

UniStayServices _services(_ControlledAuth auth) => UniStayServices(
      auth: auth,
      users: FakeUserRepository(profile: _landlord),
      properties: FakePropertyRepository(),
      reviews: UnusedReviewRepository(),
      bookings: UnusedBookingRepository(),
      chat: _EmptyChat(),
      notifications: _EmptyNotifications(),
      reports: UnusedReportRepository(),
      admin: UnusedAdminRepository(),
      devices: FakeDeviceRepository(),
      push: FakePushGateway(),
    );

void main() {
  testWidgets('a link opened while signed out opens after sign-in, across the router change', (tester) async {
    final auth = _ControlledAuth(uid: _landlord.id);
    addTearDown(auth._states.close);
    auth._current = null;
    late GoRouter signedOutRouter;

    await tester.pumpWidget(UniStayAppRoot.multiRole(
      services: _services(auth),
      title: 'UniStay',
      roleRouters: {
        UserRole.student: (session) => signedOutRouter = _router(session, UserRole.student),
        UserRole.landlord: (session) => _router(session, UserRole.landlord),
      },
    ));
    await tester.pumpAndSettle();
    signedOutRouter.go('/listing');
    await tester.pumpAndSettle();
    expect(find.text('Welcome to UniStay'), findsOneWidget);

    auth.signInAs(_landlord.id);
    await tester.pumpAndSettle();

    expect(find.text('The shared listing'), findsOneWidget);
  });

  testWidgets('landlord signs out and lands on the welcome screen, not a stale auth page', (tester) async {
    final auth = _ControlledAuth(uid: _landlord.id);
    addTearDown(auth._states.close);
    final services = UniStayServices(
      auth: auth,
      users: FakeUserRepository(profile: _landlord),
      properties: FakePropertyRepository(),
      reviews: UnusedReviewRepository(),
      bookings: UnusedBookingRepository(),
      chat: _EmptyChat(),
      notifications: _EmptyNotifications(),
      reports: UnusedReportRepository(),
      admin: UnusedAdminRepository(),
      devices: FakeDeviceRepository(),
      push: FakePushGateway(),
    );

    await tester.pumpWidget(UniStayAppRoot.multiRole(
      services: services,
      title: 'UniStay',
      roleRouters: {
        UserRole.student: (session) => _router(session, UserRole.student),
        UserRole.landlord: (session) => _router(session, UserRole.landlord),
      },
    ));
    await tester.pumpAndSettle();
    expect(find.text('landlord home'), findsOneWidget);

    await auth.signOut();
    await tester.pumpAndSettle();

    expect(find.text('Welcome to UniStay'), findsOneWidget);
    expect(find.text('Create your account'), findsNothing);
    expect(find.text('landlord home'), findsNothing);
  });
}
