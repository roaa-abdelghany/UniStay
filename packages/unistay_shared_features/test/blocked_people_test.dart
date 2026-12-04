// The "Blocked people" screen, and the Profile row that opens it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _me = UserProfile(id: 'u1', name: 'Seun Daniel', email: 'seun@uni.edu', role: UserRole.student);

const _older = BlockedUser(id: 'l1', name: 'Karim Mansour', createdAt: 1);
const _newer = BlockedUser(id: 'l2', name: 'Spam Account', createdAt: 2);

final _l = lookupAppLocalizations(const Locale('en'));

class _Chat extends UnusedChatRepository {
  _Chat(List<BlockedUser> blocked) : blocked = [...blocked];

  final List<BlockedUser> blocked;
  final unblocked = <(String, String)>[];
  final _changes = StreamController<List<BlockedUser>>.broadcast();

  /// When set, the list cannot be read.
  bool unreadable = false;

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) async* {
    if (unreadable) throw const AppFailure('no access');
    yield [...blocked];
    yield* _changes.stream;
  }

  @override
  Future<void> unblock(String uid, String otherId) async {
    unblocked.add((uid, otherId));
    blocked.removeWhere((b) => b.id == otherId);
    _changes.add([...blocked]);
  }
}

class _Notifications extends UnusedNotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// Shows [home] (or the Profile screen in a router with the blocked-people route) to a signed-in user.
Future<void> _pump(WidgetTester tester, _Chat chat, {bool fromProfile = false, Locale? locale}) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final auth = FakeAuthRepository(uid: _me.id);
  final services = UniStayServices(
    auth: auth,
    users: FakeUserRepository(profile: _me),
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: chat,
    notifications: _Notifications(),
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: auth, users: services.users);
  final router = GoRouter(
    initialLocation: fromProfile ? SharedRoutes.profile : SharedRoutes.blockedPeople,
    routes: [
      GoRoute(path: SharedRoutes.profile, builder: (_, __) => ProfileScreen(roleEntries: (_, __) => const [])),
      GoRoute(path: SharedRoutes.blockedPeople, builder: (_, __) => const BlockedPeopleScreen()),
    ],
  );
  addTearDown(() async {
    router.dispose();
    await session.close();
  });
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => SettingsCubit()),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: services.notifications)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('lists blocked people newest first, and Unblock lifts one block at a time', (tester) async {
    final chat = _Chat(const [_older, _newer]);
    await _pump(tester, chat);

    expect(find.text(_l.blockedPeopleTitle), findsOneWidget);
    expect(tester.getTopLeft(find.text('Spam Account')).dy,
        lessThan(tester.getTopLeft(find.text('Karim Mansour')).dy));

    await tester.tap(find.text(_l.unblockAction).first);
    await _settle(tester);

    expect(chat.unblocked, [('u1', 'l2')]);
    expect(find.text('Spam Account'), findsNothing);
    expect(find.text('Karim Mansour'), findsOneWidget);
    expect(find.text(_l.unblockedDone('Spam Account')), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.text(_l.unblockAction));
    await _settle(tester);

    expect(find.text(_l.blockedPeopleEmpty), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('with nobody blocked it says so', (tester) async {
    await _pump(tester, _Chat(const []));

    expect(find.text(_l.blockedPeopleEmpty), findsOneWidget);
    expect(find.text(_l.unblockAction), findsNothing);
  });

  testWidgets('a list that cannot be read is not shown as empty', (tester) async {
    await _pump(tester, _Chat(const [_older])..unreadable = true);

    expect(find.text(_l.blockedPeopleLoadFailed), findsOneWidget);
    expect(find.text(_l.blockedPeopleEmpty), findsNothing);
  });

  testWidgets('a deleted account reads as Deleted user and can be unblocked', (tester) async {
    await _pump(tester, _Chat(const [BlockedUser(id: 'gone', name: '', createdAt: 1)]));

    expect(find.text('Deleted user'), findsOneWidget);
    expect(find.text(_l.unblockAction), findsOneWidget);
  });

  testWidgets('reads right to left in Arabic', (tester) async {
    final ar = lookupAppLocalizations(const Locale('ar'));
    await _pump(tester, _Chat(const [_older]), locale: const Locale('ar'));

    expect(find.text(ar.blockedPeopleTitle), findsOneWidget);
    expect(tester.getCenter(find.text(ar.unblockAction)).dx,
        lessThan(tester.getCenter(find.text('Karim Mansour')).dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Profile opens it', (tester) async {
    await _pump(tester, _Chat(const [_older]), fromProfile: true);
    expect(find.text('Karim Mansour'), findsNothing);

    await tester.tap(find.text(_l.blockedPeopleTitle));
    await _settle(tester);

    expect(find.byType(BlockedPeopleScreen), findsOneWidget);
    expect(find.text('Karim Mansour'), findsOneWidget);
  });
}
