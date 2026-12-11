// The inbox: deleting with an undo window, "Clear all", and what a card does.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

final _now = DateTime.now();
int _at(int daysAgo, int second) =>
    DateTime(_now.year, _now.month, _now.day - daysAgo, 0, 0, second).millisecondsSinceEpoch;

AppNotification _note(
  String id,
  int createdAt, {
  bool read = false,
  NotificationType type = NotificationType.booking,
  String? bookingId,
}) =>
    AppNotification(
      id: id,
      title: 'Title $id',
      body: 'Body $id',
      type: type,
      read: read,
      createdAt: createdAt,
      bookingId: bookingId,
    );

/// Account a: two entries of today (n3 newest), one of yesterday. Account b: one old entry.
Map<String, List<AppNotification>> _boxes() => {
      'a': [
        _note('n3', _at(0, 3), type: NotificationType.visit, bookingId: 'bk1'),
        _note('n2', _at(0, 2), type: NotificationType.availability),
        _note('n1', _at(1, 1), read: true, type: NotificationType.match),
      ],
      'b': [_note('b1', _at(10, 1))],
    };

class _Inbox implements NotificationRepository {
  final boxes = _boxes();

  /// Every delete the app sent.
  final deletes = <String>[];

  /// How many entries each listening asked for.
  final limits = <int>[];
  final readCalls = <String>[];
  bool fail = false;
  final _watchers = <(String, StreamController<List<AppNotification>>)>[];

  List<AppNotification> _list(String uid) => [...?boxes[uid]]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  void _changed(String uid) {
    for (final (owner, watcher) in _watchers) {
      if (owner == uid) watcher.add(_list(uid));
    }
  }

  void arrive(String uid, AppNotification n) {
    boxes[uid]!.add(n);
    _changed(uid);
  }

  List<String> ids(String uid) => [for (final n in _list(uid)) n.id];

  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) {
    limits.add(limit);
    late final StreamController<List<AppNotification>> watcher;
    watcher = StreamController(onListen: () => watcher.add(_list(uid).take(limit).toList()));
    _watchers.add((uid, watcher));
    return watcher.stream;
  }

  @override
  Future<void> delete(String uid, String notificationId) async {
    deletes.add('$uid $notificationId');
    if (fail) throw StateError('offline');
    boxes[uid]!.removeWhere((n) => n.id == notificationId);
    _changed(uid);
  }

  @override
  Future<void> deleteAllBefore(String uid, int millis) async {
    deletes.add('$uid before $millis');
    if (fail) throw StateError('offline');
    boxes[uid]!.removeWhere((n) => n.createdAt < millis);
    _changed(uid);
  }

  @override
  Future<void> markRead(String uid, String notificationId) async => readCalls.add('$uid $notificationId');

  @override
  Future<void> markAllRead(String uid) async => readCalls.add('$uid all');
}

class _Auth extends FakeAuthRepository {
  _Auth() : super(uid: 'a');

  final changes = StreamController<String?>()..add('a');

  @override
  Stream<String?> authStateChanges() => changes.stream;
}

class _Users extends FakeUserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) =>
      Stream.value(UserProfile(id: uid, name: 'User $uid', email: '$uid@x.test', role: UserRole.student));
}

class _App {
  _App(this.inbox, this.auth);
  final _Inbox inbox;
  final _Auth auth;

  /// What the bookings screen was asked for, once per time it was opened.
  final opened = <AppNotification>[];
  int get bookingsOpened => opened.length;
}

/// A home screen showing the unread count, with the inbox pushed on top of it.
Future<_App> _pump(
  WidgetTester tester, {
  _Inbox? inbox,
  Locale locale = const Locale('en'),
  ThemeData? theme,
  Size size = const Size(400, 900),
  double textScale = 1,
  bool reduceMotion = false,
  bool open = true,
}) async {
  SharedPreferences.setMockInitialValues({'language': locale.languageCode});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = _App(inbox ?? _Inbox(), _Auth());
  final users = _Users();
  final services = UniStayServices(
    auth: app.auth,
    users: users,
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: UnusedChatRepository(),
    notifications: app.inbox,
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: app.auth, users: users);
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, __) => Scaffold(
          body: Column(
            children: [
              Text('unread ${context.watch<NotificationsCubit>().unread}'),
              TextButton(onPressed: () => context.push(SharedRoutes.notifications), child: const Text('inbox')),
            ],
          ),
        ),
      ),
      GoRoute(
        path: SharedRoutes.notifications,
        builder: (_, __) => NotificationsScreen(onOpenBookings: (_, n) => app.opened.add(n)),
      ),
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
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: app.inbox)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: theme ?? AppTheme.light,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (open) {
    await tester.tap(find.text('inbox'));
    await tester.pumpAndSettle();
  }
  return app;
}

Finder _card(String id) => find.text('Title $id');

/// The count on the home screen, which is under the inbox while that is open.
Finder _unread(int count) => find.text('unread $count', skipOffstage: false);

Future<void> _swipe(WidgetTester tester, String id, {double dx = -350}) async {
  await tester.drag(_card(id), Offset(dx, 0));
  await tester.pumpAndSettle();
}

/// Past the end of any undo window opened so far.
Future<void> _expire(WidgetTester tester) async {
  await tester.pump(NotificationsCubit.undoWindow);
  await tester.pumpAndSettle();
}

Future<void> _askToClear(WidgetTester tester) async {
  await tester.tap(find.text(_en.notificationsClearAll));
  await tester.pumpAndSettle();
}

Future<void> _confirmClear(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(_en.notificationsClearAll)));
}

Future<void> _clearAll(WidgetTester tester) async {
  await _askToClear(tester);
  await _confirmClear(tester);
  await tester.pumpAndSettle();
}

Future<void> _signIn(WidgetTester tester, _App app, String? uid) async {
  app.auth.changes.add(uid);
  await tester.pumpAndSettle();
}

double _opacityOf(WidgetTester tester, String id) =>
    tester.widget<FadeTransition>(find.ancestor(of: _card(id), matching: find.byType(FadeTransition)).first).opacity.value;

void main() {
  group('swiping a card away', () {
    testWidgets('hides it and lowers the badge at once, and sends the delete after five seconds', (tester) async {
      final app = await _pump(tester);
      expect(_unread(2), findsOneWidget);

      await _swipe(tester, 'n3');

      expect(_card('n3'), findsNothing);
      expect(_unread(1), findsOneWidget);
      expect(find.text(_en.notificationsDeleted), findsOneWidget);
      expect(find.text(_en.commonUndo), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(app.inbox.deletes, isEmpty);

      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(app.inbox.deletes, ['a n3']);
      expect(app.inbox.ids('a'), ['n2', 'n1']);
      expect(_card('n3'), findsNothing);
      expect(find.text(_en.notificationsDeleted), findsNothing);
    });

    testWidgets('shows red behind the card while it moves', (tester) async {
      await _pump(tester);
      final gesture = await tester.startGesture(tester.getCenter(_card('n3')));
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-60, 0));
      await tester.pump();

      final red = find.byWidgetPredicate(
        (w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == AppColors.rose600,
      );
      expect(red, findsOneWidget);
      expect(find.descendant(of: red, matching: find.byIcon(Icons.delete_outline_rounded)), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('toward the end edge does nothing', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3', dx: 350);
      expect(_card('n3'), findsOneWidget);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
    });

    testWidgets('in Arabic goes to the right, the start edge', (tester) async {
      final app = await _pump(tester, locale: const Locale('ar'));
      await _swipe(tester, 'n3', dx: -350);
      expect(_card('n3'), findsOneWidget);

      await _swipe(tester, 'n3', dx: 350);
      expect(_card('n3'), findsNothing);
      expect(find.text(_ar.notificationsDeleted), findsOneWidget);
      expect(find.text(_ar.commonUndo), findsOneWidget);
      await _expire(tester);
      expect(app.inbox.deletes, ['a n3']);
    });

    testWidgets('two in quick succession both go, each on its own time', (tester) async {
      final app = await _pump(tester);
      await tester.drag(_card('n3'), const Offset(-350, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250)); // the first card is still collapsing
      await tester.drag(_card('n2'), const Offset(-350, 0));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_card('n3'), findsNothing);
      expect(_card('n2'), findsNothing);
      await _expire(tester);
      expect(app.inbox.deletes, ['a n3', 'a n2']);
    });

    testWidgets('is also offered to screen readers', (tester) async {
      final app = await _pump(tester);
      final semantics = tester.widget<Semantics>(find
          .ancestor(
            of: _card('n3'),
            matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.customSemanticsActions != null),
          )
          .first);
      final action = semantics.properties.customSemanticsActions!.entries.single;
      expect(action.key.label, _en.commonDelete);
      action.value();
      await tester.pumpAndSettle();

      expect(_card('n3'), findsNothing);
      await _expire(tester);
      expect(app.inbox.deletes, ['a n3']);
    });
  });

  group('the undo window', () {
    testWidgets('undo restores the card and sends no delete', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3');

      await tester.tap(find.text(_en.commonUndo));
      await tester.pumpAndSettle();

      expect(_card('n3'), findsOneWidget);
      expect(_unread(2), findsOneWidget);
      expect(find.text(_en.notificationsDeleted), findsNothing);
      await _expire(tester);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
      expect(app.inbox.ids('a'), ['n3', 'n2', 'n1']);
    });

    testWidgets('undo takes back the latest deletion; the earlier one still happens', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3');
      await _swipe(tester, 'n2');

      await tester.tap(find.text(_en.commonUndo));
      await tester.pumpAndSettle();
      expect(_card('n2'), findsOneWidget);
      expect(_card('n3'), findsNothing);

      await _expire(tester);
      expect(app.inbox.deletes, ['a n3']);
    });

    testWidgets('leaving the screen still sends the delete', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3');

      await tester.tap(find.byType(CircleIconBtn));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsNothing);
      expect(_unread(1), findsOneWidget);
      expect(app.inbox.deletes, isEmpty);

      await _expire(tester);
      expect(app.inbox.deletes, ['a n3']);
      expect(_unread(1), findsOneWidget);
      expect(find.text(_en.notificationsDeleted), findsNothing);
    });

    testWidgets('undo still works from the next screen, and coming back shows it still pending', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3');
      await tester.tap(find.byType(CircleIconBtn));
      await tester.pumpAndSettle();
      await tester.tap(find.text('inbox'));
      await tester.pumpAndSettle();
      expect(_card('n3'), findsNothing);
      await tester.tap(find.byType(CircleIconBtn));
      await tester.pumpAndSettle();

      await tester.tap(find.text(_en.commonUndo));
      await tester.pumpAndSettle();
      expect(_unread(2), findsOneWidget);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
    });

    testWidgets('signing out sends nothing, and the entries are there next time', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3');

      await _signIn(tester, app, null);
      expect(find.text(_en.notificationsDeleted), findsNothing);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);

      await _signIn(tester, app, 'a');
      expect(_card('n3'), findsOneWidget);
      expect(_unread(2), findsOneWidget);
    });

    testWidgets('switching account deletes nothing, of either account', (tester) async {
      final app = await _pump(tester);
      await _swipe(tester, 'n3');
      await _clearAll(tester);

      await _signIn(tester, app, 'b');

      expect(_card('b1'), findsOneWidget);
      expect(_card('n3'), findsNothing);
      expect(_unread(1), findsOneWidget);
      expect(find.text(_en.commonUndo), findsNothing);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
      expect(app.inbox.ids('a'), ['n3', 'n2', 'n1']);
      expect(app.inbox.ids('b'), ['b1']);
    });

    testWidgets('switching account while "Clear all" is being confirmed deletes nothing', (tester) async {
      final app = await _pump(tester);
      await _askToClear(tester);
      await _signIn(tester, app, 'b');

      await _confirmClear(tester);
      await tester.pumpAndSettle();

      expect(_card('b1'), findsOneWidget);
      expect(find.text(_en.notificationsCleared), findsNothing);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
    });

    testWidgets('a delete that fails brings the card back and says so', (tester) async {
      final app = await _pump(tester);
      app.inbox.fail = true;
      await _swipe(tester, 'n3');

      await _expire(tester);

      expect(app.inbox.deletes, ['a n3']);
      expect(_card('n3'), findsOneWidget);
      expect(_unread(2), findsOneWidget);
      expect(find.text(_en.notificationsDeleteFailed), findsOneWidget);
    });
  });

  group('Clear all', () {
    testWidgets('asks first, and cancelling changes nothing', (tester) async {
      final app = await _pump(tester);
      await _askToClear(tester);
      expect(find.text(_en.notificationsClearTitle), findsOneWidget);
      expect(find.text(_en.notificationsClearMessage), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(_card('n3'), findsOneWidget);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
    });

    testWidgets('cards leave one after the other, and the delete waits for the window', (tester) async {
      final app = await _pump(tester);
      final newest = app.inbox.boxes['a']!.first.createdAt;
      await _askToClear(tester);
      await _confirmClear(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(_unread(0), findsOneWidget);
      expect(_opacityOf(tester, 'n3'), lessThan(_opacityOf(tester, 'n2')));
      expect(_opacityOf(tester, 'n2'), lessThan(_opacityOf(tester, 'n1')));

      await tester.pumpAndSettle();
      expect(find.textContaining('Title '), findsNothing);
      expect(find.text(_en.notificationsEmpty), findsOneWidget);
      expect(find.text(_en.notificationsCleared), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(app.inbox.deletes, isEmpty);

      await _expire(tester);
      expect(app.inbox.deletes, ['a before ${newest + 1}']);
      expect(app.inbox.ids('a'), isEmpty);
      expect(find.text(_en.notificationsCleared), findsNothing);
    });

    testWidgets('undo brings everything back and sends nothing', (tester) async {
      final app = await _pump(tester);
      await _clearAll(tester);

      await tester.tap(find.text(_en.commonUndo));
      await tester.pumpAndSettle();

      for (final id in ['n3', 'n2', 'n1']) {
        expect(_card(id), findsOneWidget);
        expect(_opacityOf(tester, id), 1);
      }
      expect(_unread(2), findsOneWidget);
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
    });

    testWidgets('undo while the cards are still leaving shows them in place', (tester) async {
      final app = await _pump(tester);
      final cubit = tester.element(find.byType(NotificationsScreen)).read<NotificationsCubit>();
      await _askToClear(tester);
      await _confirmClear(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // The snack bar is still arriving, so the removal is taken back directly.
      tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      expect(tester.takeException(), isNull);
      expect(cubit.state.items, hasLength(3));
      expect(_card('n3'), findsOneWidget);
      expect(_opacityOf(tester, 'n3'), 1);
      await tester.pumpAndSettle();
      await _expire(tester);
      expect(app.inbox.deletes, isEmpty);
    });

    testWidgets('what arrives afterwards survives, also what arrived while confirming', (tester) async {
      final app = await _pump(tester);
      await _askToClear(tester);
      app.inbox.arrive('a', _note('late1', _at(0, 10)));
      await tester.pumpAndSettle();
      await _confirmClear(tester);
      await tester.pumpAndSettle();
      expect(_card('late1'), findsOneWidget);
      expect(_card('n3'), findsNothing);

      app.inbox.arrive('a', _note('late2', _at(0, 20)));
      await tester.pumpAndSettle();
      expect(_card('late2'), findsOneWidget);
      expect(_unread(2), findsOneWidget);

      await _expire(tester);
      expect(app.inbox.ids('a'), ['late2', 'late1']);
      expect(_card('late1'), findsOneWidget);
      expect(_card('late2'), findsOneWidget);
      expect(_unread(2), findsOneWidget);
    });

    testWidgets('leaving the screen while the cards leave still sends the delete', (tester) async {
      final app = await _pump(tester);
      await _askToClear(tester);
      await _confirmClear(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      GoRouter.of(tester.element(find.byType(NotificationsScreen))).pop();
      await tester.pumpAndSettle();

      await _expire(tester);
      expect(tester.takeException(), isNull);
      expect(app.inbox.deletes, hasLength(1));
      expect(app.inbox.ids('a'), isEmpty);
    });

    testWidgets('with reduced motion the cards are gone at once', (tester) async {
      final app = await _pump(tester, reduceMotion: true);
      await _askToClear(tester);
      await _confirmClear(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));

      expect(find.textContaining('Title '), findsNothing);
      final opacity = tester.widget<Opacity>(
        find.ancestor(of: find.byType(EmptyState), matching: find.byType(Opacity)).first,
      );
      expect(opacity.opacity, 1);
      await tester.pumpAndSettle();
      await _expire(tester);
      expect(app.inbox.ids('a'), isEmpty);
    });

    testWidgets('is not offered on an empty inbox, which rises into place', (tester) async {
      final inbox = _Inbox()..boxes['a']!.clear();
      await _pump(tester, inbox: inbox, open: false);
      await tester.tap(find.text('inbox'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final fading = find.ancestor(of: find.byType(EmptyState), matching: find.byType(Opacity)).first;
      expect(tester.widget<Opacity>(fading).opacity, lessThan(1));
      await tester.pumpAndSettle();

      expect(tester.widget<Opacity>(fading).opacity, 1);
      expect(find.text(_en.notificationsClearAll), findsNothing);
    });
  });

  group('the list', () {
    testWidgets('is grouped under day headers, with an icon for each type', (tester) async {
      final inbox = _Inbox();
      final older = _at(10, 1);
      inbox.boxes['a']!.add(_note('n0', older, type: NotificationType.price));
      await _pump(tester, inbox: inbox);

      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      final date = dateText(_en, older);
      expect(find.text(_en.commonToday), findsOneWidget);
      expect(find.text(_en.commonYesterday), findsOneWidget);
      expect(top(_en.commonToday), lessThan(top('Title n3')));
      expect(top('Title n2'), lessThan(top(_en.commonYesterday)));
      expect(top(_en.commonYesterday), lessThan(top('Title n1')));
      expect(top('Title n1'), lessThan(top(date)));
      expect(top(date), lessThan(top('Title n0')));
      for (final icon in [
        Icons.directions_walk_rounded,
        Icons.home_work_outlined,
        Icons.auto_awesome_rounded,
        Icons.sell_outlined,
      ]) {
        expect(find.byIcon(icon), findsOneWidget);
      }
    });

    testWidgets('a header goes with the last card of its day', (tester) async {
      await _pump(tester);
      await _swipe(tester, 'n1');
      expect(find.text(_en.commonYesterday), findsNothing);
      expect(find.text(_en.commonToday), findsOneWidget);
      await _expire(tester);
    });

    testWidgets('a tap marks the entry read, and opens the bookings screen for a booking', (tester) async {
      final app = await _pump(tester);

      await tester.tap(_card('n3'));
      await tester.pump();
      expect(app.inbox.readCalls, ['a n3']);
      expect(app.bookingsOpened, 1);
      expect(app.opened.single.id, 'n3');

      await tester.tap(_card('n2'));
      await tester.pump();
      expect(app.inbox.readCalls, ['a n3', 'a n2']);
      expect(app.bookingsOpened, 1);

      // Read already and about no booking: nothing to do.
      await tester.tap(_card('n1'));
      await tester.pumpAndSettle();
      expect(app.inbox.readCalls, hasLength(2));
      expect(app.bookingsOpened, 1);
    });

    testWidgets('"Mark all read" is still there', (tester) async {
      final app = await _pump(tester);
      await tester.tap(find.text(_en.notificationsMarkAllRead));
      await tester.pump();
      expect(app.inbox.readCalls, ['a all']);
    });

    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final dark in [false, true]) {
        testWidgets('fits 360 px with large text (${locale.languageCode}, ${dark ? 'dark' : 'light'})',
            (tester) async {
          final l = lookupAppLocalizations(locale);
          await _pump(
            tester,
            locale: locale,
            theme: dark ? AppTheme.dark : AppTheme.light,
            size: const Size(360, 740),
            textScale: 1.6,
          );
          expect(tester.takeException(), isNull);

          await tester.tap(find.text(l.notificationsClearAll));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(l.notificationsClearAll)));
          await tester.pumpAndSettle();
          expect(find.text(l.notificationsCleared), findsOneWidget);
          expect(find.text(l.notificationsEmpty), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _expire(tester);
        });
      }
    }
  });

  testWidgets('the newest 30 are listened to, and "Load more" asks for more', (tester) async {
    final inbox = _Inbox();
    inbox.boxes['a'] = [for (var i = 0; i < 35; i++) _note('m$i', _at(0, i), read: true)];
    await _pump(tester, inbox: inbox, size: const Size(400, 6000));
    expect(inbox.limits, [30]);
    expect(find.text('Title m34'), findsOneWidget);
    expect(find.text('Title m4'), findsNothing);

    final more = find.text(lookupAppLocalizations(const Locale('en')).commonLoadMore);
    await tester.scrollUntilVisible(more, 400, scrollable: find.byType(Scrollable).last);
    await tester.tap(more);
    await tester.pumpAndSettle();

    expect(inbox.limits, [30, 60]);
    expect(find.text('Title m0'), findsOneWidget);
    expect(more, findsNothing);
  });
}
