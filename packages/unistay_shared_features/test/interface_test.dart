// The profile's groups, the rail of a wide window, and lists that say they could not be read
// instead of saying they are empty.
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

final _l = lookupAppLocalizations(const Locale('en'));

const _student = UserProfile(id: 'u1', name: 'Seun Daniel', email: 'seun@uni.edu', role: UserRole.student);

/// Fails the first time each list is read, and answers empty afterwards.
class _Chat extends UnusedChatRepository {
  int conversationReads = 0;
  int blockedReads = 0;
  bool blockedFails = false;

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) =>
      ++conversationReads == 1 ? Stream.error(StateError('unavailable')) : Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) =>
      ++blockedReads == 1 && blockedFails ? Stream.error(StateError('unavailable')) : Stream.value(const []);
}

class _Notifications implements NotificationRepository {
  _Notifications({this.fails = false});

  final bool fails;
  int reads = 0;

  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) =>
      ++reads == 1 && fails ? Stream.error(StateError('unavailable')) : Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester tester, Widget screen, {_Chat? chat, _Notifications? notifications}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(uid: _student.id)..emailVerified = true;
  final services = UniStayServices(
    auth: auth,
    users: FakeUserRepository(profile: _student),
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: chat ?? _Chat(),
    notifications: notifications ?? _Notifications(),
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: auth, users: services.users, push: services.push);
  addTearDown(session.close);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => SettingsCubit()),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: services.notifications)),
          BlocProvider(create: (_) => ConversationsCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => UnreadMessagesCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: screen,
        ),
      ),
    ),
  );
  await _frames(tester);
}

void main() {
  testWidgets('the profile is grouped into Activity, Preferences and Support', (tester) async {
    await _pump(
      tester,
      ProfileScreen(
        roleEntries: (_, __) => [ProfileMenuEntry(icon: Icons.favorite, label: 'My own entry', onTap: () {})],
      ),
    );

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final order = [
      _l.profileGroupActivity,
      'My own entry',
      _l.notificationsTitle,
      _l.verificationTitle,
      _l.profileGroupPreferences,
      _l.profilePushNotifications,
      _l.profileLanguage,
      _l.profileDarkMode,
      _l.blockedPeopleTitle,
      _l.profileGroupSupport,
      _l.profileHelpSupport,
      _l.profileTermsPrivacy,
      _l.profileLogout,
    ];
    for (var i = 1; i < order.length; i++) {
      expect(top(order[i]), greaterThan(top(order[i - 1])), reason: '${order[i]} comes after ${order[i - 1]}');
    }
  });

  group('a list that cannot be read says so, and can be tried again', () {
    Future<void> check(WidgetTester tester, {required String failed, required String empty}) async {
      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text(failed), findsOneWidget);
      expect(find.text(empty), findsNothing);

      await tester.tap(find.text(_l.commonRetry));
      await _frames(tester);

      expect(find.byType(ErrorState), findsNothing);
      expect(find.text(empty), findsOneWidget);
    }

    testWidgets('messages', (tester) async {
      await _pump(tester, const MessagesScreen());
      await check(tester, failed: _l.messagesLoadFailed, empty: _l.messagesEmptyTitle);
    });

    testWidgets('notifications', (tester) async {
      await _pump(tester, NotificationsScreen(onOpenBookings: (_, __) {}), notifications: _Notifications(fails: true));
      await check(tester, failed: _l.notificationsLoadFailed, empty: _l.notificationsEmpty);
    });

    testWidgets('blocked people', (tester) async {
      await _pump(tester, const BlockedPeopleScreen(), chat: _Chat()..blockedFails = true);
      await check(tester, failed: _l.blockedPeopleLoadFailed, empty: _l.blockedPeopleEmpty);
    });
  });

  group('the tabs', () {
    Future<void> open(WidgetTester tester, double width, {bool verified = true}) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = FakeAuthRepository(uid: _student.id)..emailVerified = verified;
      final services = UniStayServices(
        auth: auth,
        users: FakeUserRepository(profile: _student),
        properties: FakePropertyRepository(),
        reviews: UnusedReviewRepository(),
        bookings: UnusedBookingRepository(),
        chat: _Chat(),
        notifications: _Notifications(),
        reports: UnusedReportRepository(),
        admin: UnusedAdminRepository(),
        devices: FakeDeviceRepository(),
        push: FakePushGateway(),
      );
      await tester.pumpWidget(UniStayAppRoot(
        services: services,
        role: UserRole.student,
        title: 'UniStay',
        routerBuilder: (_) => GoRouter(
          initialLocation: '/one',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, __, shell) => NavShell(
                navigationShell: shell,
                items: [
                  NavItem(icon: Icons.home_outlined, label: (_) => 'First'),
                  NavItem(icon: Icons.search, label: (_) => 'Second'),
                ],
              ),
              branches: [
                for (final path in ['/one', '/two'])
                  StatefulShellBranch(routes: [
                    GoRoute(path: path, builder: (_, __) => Scaffold(body: _Counter(path))),
                  ]),
              ],
            ),
          ],
        ),
      ));
      await _frames(tester);
    }

    final rail = find.byKey(const ValueKey('side-rail'));
    bool hasBottomBar(WidgetTester tester) =>
        tester.widget<Scaffold>(find.ancestor(of: find.text('First'), matching: find.byType(Scaffold)).last)
            .bottomNavigationBar !=
        null;

    testWidgets('are a bar along the bottom of a narrow window, whose content is a phone wide', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, 600);

      expect(find.bySemanticsLabel('Second'), findsOneWidget);
      semantics.dispose();
      expect(rail, findsNothing);
      expect(hasBottomBar(tester), isTrue);
      expect(tester.getSize(find.byType(NavShell)).width, AppLayout.phoneWidth);
    });

    testWidgets('are a rail at the side of a wide window, whose content is capped', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, 1400);

      expect(rail, findsOneWidget);
      expect(hasBottomBar(tester), isFalse);
      expect(tester.getSize(find.byType(NavShell)).width, AppLayout.maxContentWidth);
      // The rail is at the start edge, beside the page.
      expect(tester.getTopRight(rail).dx, lessThanOrEqualTo(tester.getTopLeft(find.text('/one: 0')).dx));
      expect(tester.getSemantics(find.bySemanticsLabel('First')),
          isSemantics(label: 'First', isButton: true, isSelected: true, hasTapAction: true));
      expect(tester.getSize(find.ancestor(of: find.text('First'), matching: find.byType(InkResponse))).height,
          greaterThanOrEqualTo(48));
      semantics.dispose();

      await tester.tap(find.text('Second'));
      await _frames(tester);
      expect(find.text('/two: 0'), findsOneWidget);
    });

    for (final width in [600.0, 1400.0]) {
      testWidgets('leave the banner above them to screen readers at ${width.round()}', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(tester, width, verified: false);

        expect(find.bySemanticsLabel(_l.verifyIHaveVerified), findsOneWidget);
        expect(find.bySemanticsLabel('First'), findsOneWidget);
        semantics.dispose();
      });
    }

    testWidgets('keep their state when the window is resized', (tester) async {
      await open(tester, 600);
      await tester.tap(find.text('/one: 0'));
      await tester.pump();

      tester.view.physicalSize = const Size(1000, 900);
      await _frames(tester);
      expect(rail, findsOneWidget);
      expect(find.text('/one: 1'), findsOneWidget);

      tester.view.physicalSize = const Size(500, 900);
      await _frames(tester);
      expect(rail, findsNothing);
      expect(find.text('/one: 1'), findsOneWidget);
    });
  });
}

/// A button that counts its taps, to show whether a tab kept its state.
class _Counter extends StatefulWidget {
  const _Counter(this.name);

  final String name;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(onPressed: () => setState(() => _taps++), child: Text('${widget.name}: $_taps')),
      );
}
