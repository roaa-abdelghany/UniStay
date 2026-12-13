// The apps' own routers: a notification about a booking opens that role's bookings screen, on the card
// of that booking's kind.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/router.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/router.dart';
import 'package:student_mobile/screens/booking_screens.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

AppNotification _note(String id, String title, NotificationType type, String bookingId, [String time = '']) =>
    AppNotification(
      id: id,
      title: title,
      body: 'Open it',
      type: type,
      read: true,
      createdAt: 1,
      bookingId: bookingId,
      args: {if (time.isNotEmpty) 'time': time},
    );

/// The server types an answer to a visit as a booking entry, so the booking says what it is.
final _visitAnswered = _note('n1', 'About a visit', NotificationType.booking, 'visit-1');
final _stayAnswered = _note('n2', 'About a stay', NotificationType.booking, 'stay-1');

/// Bookings that are not among those loaded.
final _oldVisit = _note('n3', 'About an old visit', NotificationType.visit, 'gone-1');
final _oldVisitAnswered = _note('n4', 'An old visit answered', NotificationType.booking, 'gone-2', '11:00 AM');
final _oldStayAnswered =
    _note('n5', 'An old stay answered', NotificationType.booking, 'gone-3', Booking.moveInSlot);

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) =>
      Stream.value([_visitAnswered, _stayAnswered, _oldVisit, _oldVisitAnswered, _oldStayAnswered]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Properties extends FakePropertyRepository {
  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(const []);
}

Booking _booking(String id, BookingKind kind) => Booking(
      id: id,
      propertyId: 'listing-1',
      propertyTitle: 'Sunrise Residence',
      propertyPhoto: '',
      propertyRent: 3800,
      studentId: studentProfile.id,
      studentName: 'Sara Adel',
      studentPhone: '',
      landlordId: studentProfile.id,
      kind: kind,
      date: '2099-12-01',
      timeSlot: kind == BookingKind.visit ? '10:00 AM' : Booking.moveInSlot,
      roomOption: '',
      notes: '',
      status: BookingStatus.accepted,
      createdAt: 0,
    );

class _Bookings extends FakeBookingRepository {
  _Bookings() : super(bookings: [_booking('visit-1', BookingKind.visit), _booking('stay-1', BookingKind.booking)]);

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value(bookings);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => Stream.value(const []);

  @override
  Stream<Booking?> watchById(String bookingId) =>
      Stream.value(bookings.where((b) => b.id == bookingId).firstOrNull);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Type _bookingsScreen(UserRole role) => role == UserRole.student ? MyBookingsScreen : BookingRequestsScreen;

/// The app of [role], signed in, on its first screen.
Future<GoRouter> _app(WidgetTester tester, UserRole role) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the app's, so the text is scaled down to fit the dashboard.
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final auth = FakeAuthRepository();
  final services = buildServices(
    auth: auth,
    users: FakeUserRepository(
      profile: UserProfile(id: studentProfile.id, name: 'Test User', email: 'user@x.test', role: role),
    ),
    properties: _Properties(),
    bookings: _Bookings(),
    notifications: _Notifications(),
  );
  late GoRouter router;
  await tester.pumpWidget(UniStayAppRoot(
    services: services,
    role: role,
    title: 'UniStay',
    routerBuilder: (session) =>
        router = role == UserRole.student ? buildStudentRouter(session) : buildLandlordRouter(session),
    extraProviders: (session, s) => [
      BlocProvider<HomeFeedCubit>(create: (_) => HomeFeedCubit(session: session, properties: s.properties)),
      BlocProvider<StudentBookingsCubit>(
          create: (_) => StudentBookingsCubit(session: session, bookings: s.bookings)),
      BlocProvider<CompareCubit>(create: (_) => CompareCubit(session: session)),
      BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
      BlocProvider<SearchCubit>(create: (_) => SearchCubit(session: session)),
      BlocProvider<SearchResultsCubit>(
          create: (ctx) => SearchResultsCubit(search: ctx.read<SearchCubit>(), properties: s.properties)),
      BlocProvider<LandlordPropertiesCubit>(
          create: (_) => LandlordPropertiesCubit(session: session, properties: s.properties)),
      BlocProvider<LandlordBookingsCubit>(
          create: (_) => LandlordBookingsCubit(session: session, bookings: s.bookings)),
      BlocProvider<LandlordPendingCubit>(
          create: (_) => LandlordPendingCubit(session: session, bookings: s.bookings)),
      BlocProvider<LandlordAgendaCubit>(
          create: (_) => LandlordAgendaCubit(session: session, bookings: s.bookings)),
    ],
  ));
  auth.emitUid(studentProfile.id);
  await _frames(tester);
  return router;
}

/// Opens the inbox on top of the current screen and taps [notification].
Future<void> _tapNotification(WidgetTester tester, GoRouter router, AppNotification notification) async {
  router.push(SharedRoutes.notifications);
  await _frames(tester);
  await tester.tap(find.text(notification.title));
  await _frames(tester);
}

/// The card selected on the bookings screen.
BookingKind _selected(WidgetTester tester) => BookingKind.values.singleWhere(
    (kind) => tester.widget<SelectCard>(find.byKey(ValueKey(kind))).selected);

void main() {
  final cases = {
    _visitAnswered: BookingKind.visit,
    _stayAnswered: BookingKind.booking,
    _oldVisit: BookingKind.visit,
    _oldVisitAnswered: BookingKind.visit,
    _oldStayAnswered: BookingKind.booking,
  };

  for (final role in UserRole.values) {
    for (final MapEntry(key: notification, value: kind) in cases.entries) {
      testWidgets('the ${role.name} app opens "${notification.title}" on the ${kind.name} card', (tester) async {
        final router = await _app(tester, role);

        await _tapNotification(tester, router, notification);

        expect(tester.takeException(), isNull);
        expect(find.byType(_bookingsScreen(role)), findsOneWidget);
        expect(find.byType(NotificationsScreen), findsNothing);
        expect(_selected(tester), kind);
      });
    }
  }

  for (final role in UserRole.values) {
    for (final (id, kind, tapped) in [
      ('visit-1', BookingKind.visit, true),
      ('stay-1', BookingKind.booking, true),
      // A web build is taken to the address, replacing the screens it showed.
      ('visit-1', BookingKind.visit, false),
    ]) {
      testWidgets('a tapped push opens that request in the ${role.name} app (${kind.name}, tapped: $tapped)',
          (tester) async {
        final router = await _app(tester, role);
        final target = PushTarget(kind: PushKind.booking, uid: studentProfile.id, id: id);

        tapped ? openPush(router, target, signedIn: true) : router.go(target.location);
        await _frames(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(_bookingsScreen(role)), findsOneWidget);
        expect(_selected(tester), kind);
        // That request, framed.
        expect(find.byType(RequestHighlight), findsOneWidget);
        expect(
            find.descendant(of: find.byType(RequestHighlight), matching: find.text('Sunrise Residence')),
            findsOneWidget);
      });
    }

    testWidgets('pushes tapped one after another, over other screens, each arrive in the ${role.name} app',
        (tester) async {
      final router = await _app(tester, role);
      router.push(SharedRoutes.help);
      await _frames(tester);

      for (final (id, kind) in [('visit-1', BookingKind.visit), ('stay-1', BookingKind.booking)]) {
        openPush(router, PushTarget(kind: PushKind.booking, uid: studentProfile.id, id: id), signedIn: true);
        await _frames(tester);
        expect(tester.takeException(), isNull);
        expect(_selected(tester), kind);
      }
      openPush(router, PushTarget(kind: PushKind.verification, uid: studentProfile.id), signedIn: true);
      await _frames(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(VerificationScreen), findsOneWidget);
    });

    testWidgets('a tapped listing or verification push has somewhere to go in the ${role.name} app', (tester) async {
      final router = await _app(tester, role);

      router.go(PushTarget(kind: PushKind.listings, uid: studentProfile.id).location);
      await _frames(tester);

      expect(tester.takeException(), isNull);
      if (role == UserRole.landlord) {
        expect(router.routerDelegate.currentConfiguration.uri.path, LandlordRoutes.properties);
      } else {
        expect(find.byType(NotificationsScreen), findsOneWidget);
      }
    });
  }

  testWidgets('the landlord requests tab, already open, follows each notification', (tester) async {
    final router = await _app(tester, UserRole.landlord);
    router.go(LandlordRoutes.requests);
    await _frames(tester);
    expect(_selected(tester), BookingKind.booking);

    await _tapNotification(tester, router, _visitAnswered);
    expect(_selected(tester), BookingKind.visit);

    // The landlord moves to the other card; the same notification brings the visits back.
    await tester.tap(find.text(_l.requestKindBookings));
    await _frames(tester);
    expect(_selected(tester), BookingKind.booking);
    await _tapNotification(tester, router, _visitAnswered);
    expect(_selected(tester), BookingKind.visit);

    await _tapNotification(tester, router, _stayAnswered);
    expect(_selected(tester), BookingKind.booking);
  });

  testWidgets('leaving the landlord requests tab and coming back keeps the chosen card', (tester) async {
    final router = await _app(tester, UserRole.landlord);
    await _tapNotification(tester, router, _visitAnswered);
    await tester.tap(find.text(_l.requestKindBookings));
    await _frames(tester);

    await tester.tap(find.text(_l.navDashboard));
    await _frames(tester);
    expect(find.byType(BookingRequestsScreen), findsNothing);
    await tester.tap(find.text(_l.navRequests));
    await _frames(tester);

    expect(_selected(tester), BookingKind.booking);
  });
}
