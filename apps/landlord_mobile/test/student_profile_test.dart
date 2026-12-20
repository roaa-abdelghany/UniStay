// The landlord's way to a student's profile, through the app's own router: from a request card and
// from a conversation's header.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/router.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

const _landlord = UserProfile(id: 'landlord-1', name: 'Omar Hassan', email: 'omar@x.test', role: UserRole.landlord);

const _name = 'Abdelrahman Mohamed Hassan El Sayed';
const _phone = '01000000000';

class _Auth implements AuthRepository {
  @override
  Stream<String?> authStateChanges() => Stream.value(_landlord.id);

  @override
  String? get currentUserId => _landlord.id;

  @override
  bool get isEmailVerified => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserRepository {
  final asked = <String>[];

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_landlord);

  @override
  Future<StudentCard?> studentCard(String studentId) async {
    asked.add(studentId);
    return StudentCard(
      id: studentId,
      name: _name,
      university: 'Cairo University, Giza',
      memberSince: DateTime(2025, 9, 15).millisecondsSinceEpoch,
      verified: true,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Booking _request(String studentId, String name, {BookingStatus status = BookingStatus.pending}) => Booking(
      id: 'b-$studentId',
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: studentId,
      studentName: name,
      studentPhone: name.isEmpty ? '' : _phone,
      landlordId: _landlord.id,
      kind: BookingKind.booking,
      date: isoDate(DateTime.now().add(const Duration(days: 10))),
      timeSlot: Booking.moveInSlot,
      durationMonths: 12,
      roomOption: '',
      notes: '',
      status: status,
      createdAt: 1000,
      studentVerified: true,
    );

class _Bookings implements BookingRepository {
  _Bookings(this.items);

  final List<Booking> items;

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value(items);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => Stream.value([
        for (final b in items)
          if (b.status == BookingStatus.pending) b,
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  _Chat(this.blocked);

  final List<BlockedUser> blocked;

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(blocked);

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) =>
      Stream.value(const []);

  @override
  Future<void> markThreadRead(String threadId, String uid) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Properties implements PropertyRepository {
  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Unused implements ReviewRepository, ReportRepository, AdminRepository, DeviceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No notification arrives while the app is open.
class _Push implements PushGateway {
  @override
  Stream<({String title, String body, PushTarget? target})> get foreground => const Stream.empty();

  @override
  Stream<PushTarget> get opened => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The landlord app's router, on the requests page.
Future<({GoRouter router, _Users users})> _pump(
  WidgetTester tester,
  List<Booking> bookings, {
  List<BlockedUser> blocked = const [],
  Size size = const Size(800, 4000),
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the app's, so the text is scaled down to fit the shell's tabs.
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final users = _Users();
  final requests = _Bookings(bookings);
  final chat = _Chat(blocked);
  final properties = _Properties();
  final notifications = _Notifications();
  final unused = _Unused();
  final services = UniStayServices(
    auth: _Auth(),
    users: users,
    properties: properties,
    reviews: unused,
    bookings: requests,
    chat: chat,
    notifications: notifications,
    reports: unused,
    admin: unused,
    devices: unused,
    push: _Push(),
  );
  final session = SessionCubit(auth: services.auth, users: users, requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final router = buildLandlordRouter(session);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: requests)),
          BlocProvider(create: (_) => LandlordPendingCubit(session: session, bookings: requests)),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: requests)),
          BlocProvider<LandlordAgendaCubit>(create: (_) => LandlordAgendaCubit(session: session, bookings: requests)),
          BlocProvider(create: (_) => LandlordPropertiesCubit(session: session, properties: properties)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => ConversationsCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => UnreadMessagesCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => ChatOutboxCubit(session: session, actions: services.actions)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: notifications)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: theme ?? AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
        ),
      ),
    ),
  );
  await _frames(tester);
  router.go(LandlordRoutes.requests);
  await _frames(tester);
  return (router: router, users: users);
}

final _en = lookupAppLocalizations(const Locale('en'));

ChatArgs _chatWith(String studentId, String name) => ChatArgs(
      threadId: ChatMessage.threadIdFor('p1', _landlord.id, studentId),
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      peerId: studentId,
      peerName: name,
    );

Finder get _link => find.byTooltip(_en.studentProfileOpen);

void main() {
  testWidgets("the student's name on a request card opens their profile, and nothing private", (tester) async {
    final app = await _pump(tester, [_request('s1', _name)]);

    await tester.tap(_link);
    await _frames(tester);

    expect(find.byType(StudentProfileScreen), findsOneWidget);
    expect(app.users.asked, ['s1']);
    expect(find.text(_name), findsOneWidget);
    expect(find.text('Cairo University, Giza'), findsOneWidget);
    expect(find.text('September 2025'), findsOneWidget);
    expect(find.text(_en.studentProfileVerified), findsOneWidget);
    expect(find.textContaining(_phone), findsNothing);
    expect(find.textContaining('@'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await _frames(tester);
    expect(find.byType(BookingRequestsScreen), findsOneWidget);
    expect(find.byType(StudentProfileScreen), findsNothing);
  });

  testWidgets("a conversation's header opens the student's profile", (tester) async {
    final app = await _pump(tester, const []);
    app.router.push(SharedRoutes.chat, extra: _chatWith('s2', _name));
    await _frames(tester);

    await tester.tap(find.descendant(of: find.byType(SubHeader), matching: find.text(_name)));
    await _frames(tester);

    expect(find.byType(StudentProfileScreen), findsOneWidget);
    expect(app.users.asked, ['s2']);
  });

  testWidgets('a deleted student has no profile to open, from the card or the header', (tester) async {
    final app = await _pump(tester, [_request('s1', '')]);
    expect(find.textContaining(_en.deletedUser, findRichText: true), findsOneWidget);
    expect(_link, findsNothing);

    app.router.push(SharedRoutes.chat, extra: _chatWith('s1', ''));
    await _frames(tester);
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(_link, findsNothing);
  });

  testWidgets("a blocked student's accepted request gives no way to their profile", (tester) async {
    await _pump(
      tester,
      [_request('s1', _name, status: BookingStatus.accepted)],
      blocked: const [BlockedUser(id: 's1', name: _name, createdAt: 1)],
    );
    await tester.tap(find.text(_en.bookingsUpcoming));
    await _frames(tester);

    expect(find.textContaining(_name, findRichText: true), findsOneWidget);
    expect(_link, findsNothing);
  });

  for (final language in ['en', 'ar']) {
    for (final (brightness, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
      testWidgets('the links and the profile fit 360px in $language, $brightness', (tester) async {
        final l = lookupAppLocalizations(Locale(language));
        final app = await _pump(
          tester,
          [_request('s1', _name)],
          size: const Size(360, 1600),
          locale: Locale(language),
          theme: theme,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip(l.studentProfileOpen));
        await _frames(tester);
        expect(find.text(l.studentProfileVerified), findsOneWidget);
        expect(tester.takeException(), isNull);

        app.router.pop();
        await _frames(tester);
        app.router.push(SharedRoutes.chat, extra: _chatWith('s1', _name));
        await _frames(tester);
        expect(find.byTooltip(l.studentProfileOpen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
