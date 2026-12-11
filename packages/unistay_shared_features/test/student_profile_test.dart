// A student's profile as a landlord sees it: what it shows, and what stands in its place when it
// cannot be shown.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _landlord = UserProfile(id: 'l1', name: 'Karim Mansour', email: 'karim@homes.test', role: UserRole.landlord);

final _en = lookupAppLocalizations(const Locale('en'));

final _card = StudentCard(
  id: 's1',
  name: 'Abdelrahman Mohamed Hassan El Sayed Abdelaziz',
  university: '6th of October University',
  memberSince: DateTime(2025, 9, 15).millisecondsSinceEpoch,
);

/// Each read waits for the test to answer it.
class _Users extends FakeUserRepository {
  _Users() : super(profile: _landlord);

  final reads = <Completer<StudentCard?>>[];

  @override
  Future<StudentCard?> studentCard(String studentId) {
    final read = Completer<StudentCard?>();
    reads.add(read);
    return read.future;
  }
}

class _Chat extends UnusedChatRepository {
  _Chat(this.blocked);

  List<BlockedUser> blocked;
  final _changes = StreamController<List<BlockedUser>>.broadcast();

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) async* {
    yield blocked;
    yield* _changes.stream;
  }

  @override
  Future<void> unblock(String uid, String otherId) async {
    blocked = [
      for (final b in blocked)
        if (b.id != otherId) b,
    ];
    _changes.add(blocked);
  }
}

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<_Users> _pump(
  WidgetTester tester, {
  List<BlockedUser> blocked = const [],
  Size size = const Size(360, 800),
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(uid: _landlord.id);
  final users = _Users();
  final chat = _Chat(blocked);
  final services = UniStayServices(
    auth: auth,
    users: users,
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: chat,
    notifications: UnusedNotificationRepository(),
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: auth, users: users, requiredRole: UserRole.landlord);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  final blockedCubit = BlockedCubit(session: session, chat: chat);
  addTearDown(() async {
    await blockedCubit.close();
    await session.close();
  });
  await tester.pumpWidget(RepositoryProvider<UniStayServices>.value(
    value: services,
    child: MultiBlocProvider(
      providers: [
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<BlockedCubit>.value(value: blockedCubit),
      ],
      child: MaterialApp(
        locale: locale,
        theme: theme ?? AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const StudentProfileScreen(studentId: 's1'),
      ),
    ),
  ));
  await _frames(tester);
  return users;
}

void main() {
  testWidgets('shows a spinner, then the card', (tester) async {
    final users = await _pump(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    users.reads.single.complete(_card);
    await _frames(tester);

    expect(find.text(_card.name), findsOneWidget);
    expect(find.text('6th of October University'), findsOneWidget);
    expect(find.text(_en.studentProfileMemberSince), findsOneWidget);
    expect(find.text('September 2025'), findsOneWidget);
    expect(find.text(_en.studentProfilePrivacy), findsOneWidget);
    // Not verified, so nothing says it is.
    expect(find.text(_en.studentProfileVerified), findsNothing);
  });

  testWidgets('a card that may not be read says so, and a retry reads it again', (tester) async {
    final users = await _pump(tester);
    users.reads.single.complete(null);
    await _frames(tester);
    expect(find.text(_en.studentProfileUnavailable), findsOneWidget);

    await tester.tap(find.text(_en.commonRetry));
    await _frames(tester);
    users.reads.last.complete(_card);
    await _frames(tester);

    expect(users.reads, hasLength(2));
    expect(find.text(_card.name), findsOneWidget);
    expect(find.text(_en.studentProfileUnavailable), findsNothing);
  });

  testWidgets('a failed read is an error with a retry', (tester) async {
    final users = await _pump(tester);
    users.reads.single.completeError(StateError('offline'));
    await _frames(tester);
    expect(find.text(_en.studentProfileLoadFailed), findsOneWidget);
    expect(find.text(_en.studentProfileUnavailable), findsNothing);

    await tester.tap(find.text(_en.commonRetry));
    await _frames(tester);
    users.reads.last.complete(_card);
    await _frames(tester);
    expect(find.text(_card.name), findsOneWidget);
  });

  testWidgets('a blocked student shows no card until unblocked', (tester) async {
    final users = await _pump(tester, blocked: const [BlockedUser(id: 's1', name: 'Sara', createdAt: 1)]);
    expect(find.text(_en.blockedBanner('Sara')), findsOneWidget);
    expect(users.reads, isEmpty);

    await tester.tap(find.text(_en.unblockAction));
    await _frames(tester);
    users.reads.single.complete(_card);
    await _frames(tester);

    expect(find.text(_card.name), findsOneWidget);
    // The toast takes itself away.
    await tester.pump(const Duration(seconds: 5));
    await _frames(tester);
  });

  for (final language in ['en', 'ar']) {
    for (final (brightness, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
      testWidgets('fits 360px with large text in $language, $brightness', (tester) async {
        final l = lookupAppLocalizations(Locale(language));
        final users = await _pump(tester,
            size: const Size(360, 640), locale: Locale(language), theme: theme, textScale: 2);
        users.reads.single.complete(null);
        await _frames(tester);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text(l.commonRetry));
        await _frames(tester);
        await tester.tap(find.text(l.commonRetry));
        await _frames(tester);
        expect(users.reads, hasLength(2));
        users.reads.last.complete(StudentCard(
          id: 's1',
          name: _card.name,
          university: _card.university,
          memberSince: _card.memberSince,
          verified: true,
        ));
        await _frames(tester);

        // Down the page, to its last line: everything is there and nothing overflows.
        for (final text in [
          l.studentProfileVerified,
          universityLabel(l, _card.university),
          monthYearText(l, _card.memberSince),
          l.studentProfilePrivacy,
        ]) {
          await tester.scrollUntilVisible(find.text(text), 100, scrollable: find.byType(Scrollable).first);
          expect(find.text(text), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
