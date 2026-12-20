// "My Bookings & Visits": the two cards and their counts, the order under them, and the screen and the
// review form at 360 px.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:student_mobile/router.dart';
import 'package:student_mobile/screens/booking_screens.dart';
import 'package:student_mobile/screens/reviews_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _en = lookupAppLocalizations(const Locale('en'));

/// The student's requests, delivered when the test says so.
class _LiveBookings extends FakeBookingRepository {
  final controller = StreamController<List<Booking>>.broadcast();

  @override
  Stream<List<Booking>> watchForStudent(String studentId, {int limit = 0}) => controller.stream;
}

/// Whose newest requests do not include [older], which is read by its id alone.
class _OlderRequest extends FakeBookingRepository {
  _OlderRequest(this.older, {super.bookings});

  final Booking older;

  @override
  Stream<Booking?> watchById(String bookingId) => Stream.value(bookingId == older.id ? older : null);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required UniStayServices services,
  Size size = const Size(800, 2000),
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  addTearDown(session.close);
  auth.emitUid(studentProfile.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
        ],
        // The theme and locale wrap the navigator, so sheets get them too.
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: screen,
        ),
      ),
    ),
  );
  await _settle(tester);
}

UniStayServices _services({FakeBookingRepository? bookings}) => buildServices(
      users: FakeUserRepository(profile: studentProfile),
      properties: FakePropertyRepository(listings: [sampleListing()]),
      bookings: bookings,
      reviews: FakeReviewRepository(),
    );

Booking _request(
  String title, {
  BookingKind kind = BookingKind.booking,
  BookingStatus status = BookingStatus.pending,
  int offset = 10,
  String rejectReason = '',
  String rejectNote = '',
}) =>
    Booking(
      id: title,
      propertyId: 'listing-1',
      propertyTitle: title,
      propertyPhoto: '',
      propertyRent: 3800,
      studentId: studentProfile.id,
      studentName: studentProfile.name,
      studentPhone: '',
      landlordId: 'landlord-1',
      kind: kind,
      date: isoDate(DateTime.now().add(Duration(days: offset))),
      timeSlot: kind == BookingKind.visit ? '11:00 AM' : Booking.moveInSlot,
      durationMonths: kind == BookingKind.booking ? 12 : null,
      roomOption: '',
      notes: '',
      status: status,
      createdAt: 0,
      rejectReason: rejectReason,
      rejectNote: rejectNote,
    );

(String?, String?) _counts(WidgetTester tester, BookingKind kind) {
  final card = tester.widget<SelectCard>(find.byKey(ValueKey(kind)));
  return (card.highlight, card.caption);
}

(String, String) _shows(String waiting, String total) => (_en.requestsWaiting(waiting), _en.requestsTotal(total));

Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await _settle(tester);
}

void main() {
  testWidgets('a rejected request shows the reason and the note the landlord gave', (tester) async {
    await _pump(
      tester,
      const MyBookingsScreen(),
      services: _services(
        bookings: FakeBookingRepository(bookings: [
          _request('Turned down flat',
              status: BookingStatus.rejected, rejectReason: 'date', rejectNote: 'Try the 20th instead'),
          _request('Plain refusal', status: BookingStatus.rejected),
        ]),
      ),
    );
    await _choose(tester, 'History');

    expect(find.text(_en.rejectReasonShown(_en.rejectReasonDate)), findsOneWidget);
    expect(find.text('Try the 20th instead'), findsOneWidget);
    expect(find.byKey(const Key('reject-reason-shown')), findsOneWidget, reason: 'only the one with a reason');
  });

  testWidgets('each card counts its own kind, and the list follows the card and the tab', (tester) async {
    await _pump(
      tester,
      const MyBookingsScreen(),
      services: _services(
        bookings: FakeBookingRepository(bookings: [
          _request('Accepted flat', status: BookingStatus.accepted),
          _request('Waiting flat'),
          _request('Missed flat', offset: -3),
          _request('Coming visit', kind: BookingKind.visit),
        ]),
      ),
    );

    expect(_counts(tester, BookingKind.booking), _shows('1', '3'));
    expect(_counts(tester, BookingKind.visit), _shows('1', '1'));
    expect(find.text('Needs answer'), findsNothing);
    // Upcoming: what still waits for an answer comes first.
    expect(tester.getTopLeft(find.text('Waiting flat')).dy,
        lessThan(tester.getTopLeft(find.text('Accepted flat')).dy));
    expect(find.text('Missed flat'), findsNothing);
    expect(find.text('Coming visit'), findsNothing);

    await _choose(tester, 'History');
    expect(find.text('Missed flat'), findsOneWidget);
    expect(find.text('Waiting flat'), findsNothing);

    await _choose(tester, 'Visit requests');
    expect(find.text(_en.bookingsEmptyHistory), findsOneWidget);
    await _choose(tester, 'Upcoming');
    expect(find.text('Coming visit'), findsOneWidget);
    expect(find.text('Accepted flat'), findsNothing);
  });

  testWidgets('the screen can open on the visit requests', (tester) async {
    await _pump(
      tester,
      const MyBookingsScreen(kind: BookingKind.visit),
      services: _services(
        bookings: FakeBookingRepository(bookings: [_request('Coming visit', kind: BookingKind.visit)]),
      ),
    );

    expect(find.text('Coming visit'), findsOneWidget);
    expect(tester.widget<SelectCard>(find.byKey(const ValueKey(BookingKind.visit))).selected, isTrue);
  });

  testWidgets('a request asked for that is older than those loaded is read and shown', (tester) async {
    final bookings = _OlderRequest(
      _request('Old visit', kind: BookingKind.visit, offset: -300),
      bookings: [_request('Waiting flat'), _request('Newer visit', kind: BookingKind.visit, offset: -3)],
    );
    await _pump(tester, const MyBookingsScreen(focusId: 'Old visit'), services: _services(bookings: bookings));

    expect(tester.widget<SelectCard>(find.byKey(const ValueKey(BookingKind.visit))).selected, isTrue);
    expect(find.descendant(of: find.byType(RequestHighlight), matching: find.text('Old visit')), findsOneWidget);
    expect(tester.getTopLeft(find.text('Old visit')).dy, lessThan(tester.getTopLeft(find.text('Newer visit')).dy));
  });

  testWidgets('a request asked for is shown first, framed, on its card and tab, once', (tester) async {
    final bookings = _LiveBookings();
    await _pump(tester, const MyBookingsScreen(focusId: 'Missed visit'), services: _services(bookings: bookings));

    bookings.controller.add([
      _request('Waiting flat'),
      _request('Older visit', kind: BookingKind.visit, offset: -9),
      _request('Missed visit', kind: BookingKind.visit, offset: -3),
    ]);
    await _settle(tester);

    expect(tester.widget<SelectCard>(find.byKey(const ValueKey(BookingKind.visit))).selected, isTrue);
    expect(find.descendant(of: find.byType(RequestHighlight), matching: find.text('Missed visit')), findsOneWidget);
    expect(tester.getTopLeft(find.text('Missed visit')).dy,
        lessThan(tester.getTopLeft(find.text('Older visit')).dy));

    // The student moves on: a new delivery does not bring the view back.
    await _choose(tester, 'Booking requests');
    bookings.controller.add([_request('Missed visit', kind: BookingKind.visit, offset: -3)]);
    await _settle(tester);
    expect(tester.widget<SelectCard>(find.byKey(const ValueKey(BookingKind.booking))).selected, isTrue);
  });

  testWidgets('before the requests arrive there is no number and no empty message', (tester) async {
    final bookings = _LiveBookings();
    await _pump(tester, const MyBookingsScreen(), services: _services(bookings: bookings));

    expect(_counts(tester, BookingKind.booking), _shows('…', '…'));
    expect(find.byType(EmptyState), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    bookings.controller.add(const []);
    await _settle(tester);
    expect(_counts(tester, BookingKind.booking), _shows('0', '0'));
    expect(find.text(_en.bookingsEmptyUpcoming), findsOneWidget);
  });

  testWidgets('requests that cannot be read show no number and say so', (tester) async {
    final bookings = _LiveBookings();
    await _pump(tester, const MyBookingsScreen(), services: _services(bookings: bookings));
    bookings.controller.addError(StateError('unavailable'));
    await _settle(tester);

    expect(_counts(tester, BookingKind.visit), _shows('–', '–'));
    expect(find.text(_en.requestsLoadFailed), findsOneWidget);
    expect(find.byType(EmptyState), findsNothing);
  });

  testWidgets('the link of the visit card opens the screen on it', (tester) async {
    final router = GoRouter(
      initialLocation: StudentRoutes.myBookingsOf(BookingKind.visit),
      routes: [
        GoRoute(
          path: StudentRoutes.myBookings,
          builder: (_, state) => Text('${state.uri.queryParameters['kind']}', textDirection: TextDirection.ltr),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    expect(find.text('visit'), findsOneWidget);

    // The app's own route reads it.
    final session = SessionCubit(auth: FakeAuthRepository(), users: FakeUserRepository());
    addTearDown(session.close);
    final app = buildStudentRouter(session);
    addTearDown(app.dispose);
    final route = app.configuration.routes
        .whereType<GoRoute>()
        .firstWhere((r) => r.path == StudentRoutes.myBookings);
    for (final kind in BookingKind.values) {
      late Widget built;
      await tester.pumpWidget(Builder(builder: (context) {
        built = route.builder!(
          context,
          GoRouterState(
            app.configuration,
            uri: Uri.parse(StudentRoutes.myBookingsOf(kind)),
            matchedLocation: StudentRoutes.myBookings,
            fullPath: StudentRoutes.myBookings,
            pathParameters: const {},
            pageKey: const ValueKey('bookings'),
          ),
        );
        return const SizedBox();
      }));
      expect((built as MyBookingsScreen).kind, kind);
    }
  });

  for (final language in ['en', 'ar']) {
    for (final (brightness, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
      // The test font is much wider than the app's, so a layout that fits here has room to spare.
      testWidgets('my bookings fits 360px in $language, $brightness', (tester) async {
        final l = lookupAppLocalizations(Locale(language));
        await _pump(
          tester,
          const MyBookingsScreen(),
          size: const Size(360, 1600),
          locale: Locale(language),
          theme: theme,
          services: _services(
            bookings: FakeBookingRepository(bookings: [
              _request('A flat with a rather long name near the campus'),
              _request('Accepted flat', status: BookingStatus.accepted),
              _request('Missed visit', kind: BookingKind.visit, offset: -3),
              _request('Coming visit', kind: BookingKind.visit),
            ]),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(BookingWhenLine), findsNWidgets(2));

        await _choose(tester, l.requestKindVisits);
        expect(tester.takeException(), isNull);
        // The reschedule sheet has two buttons side by side.
        await tester.tap(find.text(l.bookingReschedule));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(l.commonCancel).last);
        await tester.pumpAndSettle();

        await _choose(tester, l.bookingsHistory);
        expect(find.text('Missed visit'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the review form fits a 360x640 screen in $language, $brightness', (tester) async {
        final l = lookupAppLocalizations(Locale(language));
        await _pump(
          tester,
          const ReviewsScreen(propertyId: 'listing-1'),
          services: _services(),
          size: const Size(360, 640),
          locale: Locale(language),
          theme: theme,
        );
        await _settle(tester);
        await tester.tap(find.text(l.reviewWrite));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // The last category's stars are inside the sheet and can be picked.
        final value = find.text(reviewCategoryLabel(l, 'Value'));
        await tester.ensureVisible(value);
        await tester.pumpAndSettle();
        // The stars go under the name where there is no room beside it.
        final row = find.ancestor(of: value, matching: find.byType(Wrap)).first;
        final stars = find.descendant(of: row, matching: find.byType(IconButton));
        expect(stars, findsNWidgets(5));
        for (var i = 0; i < 5; i++) {
          final box = tester.getRect(stars.at(i));
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(360));
        }
        await tester.tap(stars.at(0));
        await tester.pumpAndSettle();
        expect(find.descendant(of: row, matching: find.byIcon(Icons.star_rounded)), findsOneWidget);

        final publish = find.text(l.reviewPublish);
        await tester.ensureVisible(publish);
        await tester.pumpAndSettle();
        expect(publish.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);

        // With the keyboard open the form scrolls instead of overflowing.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(publish);
        await tester.pumpAndSettle();
        expect(publish.hitTestable(), findsOneWidget);
      });
    }
  }
}
