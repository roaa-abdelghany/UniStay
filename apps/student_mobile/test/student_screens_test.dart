import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/booking_screens.dart';
import 'package:student_mobile/screens/filters_screen.dart';
import 'package:student_mobile/screens/reviews_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

/// Lets the fake streams deliver their events, then rebuilds the tree.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump();
}

/// The booking form is a lazy list; a taller surface keeps the submit button built.
void tallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}

/// Builds [child] with the providers the student screens read. The session is signed in as [studentProfile].
Future<SessionCubit> _pumpScreen(
  WidgetTester tester,
  Widget child, {
  required UniStayServices services,
  SearchCubit? search,
  Locale? locale,
}) async {
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  addTearDown(session.close);
  auth.emitUid(studentProfile.id);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(value: services),
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<StudentBookingsCubit>(
          create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings),
        ),
        BlocProvider<SearchCubit>.value(value: search ?? SearchCubit()),
        BlocProvider<CompareCubit>(create: (_) => CompareCubit()),
        BlocProvider<BlockedCubit>(create: (_) => BlockedCubit(session: session, chat: services.chat)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: child),
    ),
  );
  await _settle(tester);
  return session;
}

void main() {
  group('booking validation', () {
    testWidgets('a second active visit request for the same listing shows the domain message', (tester) async {
      tallSurface(tester);
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        bookings: FakeBookingRepository(bookings: [sampleVisit()]),
      );
      await _pumpScreen(tester, const BookingScreen(propertyId: 'listing-1'), services: services);

      final submit = find.text('Confirm Visit Appointment');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await _settle(tester);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('You already have an active request for this property.'), findsOneWidget);
      expect((services.bookings as FakeBookingRepository).created, isEmpty);
      // Let the toast's auto-dismiss timer run out.
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a fully booked listing cannot be submitted', (tester) async {
      tallSurface(tester);
      final full = sampleListing(availability: AvailabilityStatus.fullyBooked);
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [full]),
      );
      await _pumpScreen(tester, const BookingScreen(propertyId: 'listing-1'), services: services);

      final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
      expect(button.onPressed, isNull);
    });
  });

  group('my bookings', () {
    final today = DateTime.now();
    String day(int offset) => isoDate(DateTime(today.year, today.month, today.day + offset));

    Booking request(String title,
            {required int offset, BookingStatus status = BookingStatus.pending, BookingKind kind = BookingKind.visit}) =>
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
          date: day(offset),
          timeSlot: kind == BookingKind.visit ? '10:00 AM' : Booking.moveInSlot,
          durationMonths: kind == BookingKind.booking ? 9 : null,
          roomOption: '',
          notes: '',
          status: status,
          createdAt: 0,
        );

    Future<void> open(WidgetTester tester, List<Booking> bookings) async {
      tallSurface(tester);
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        bookings: FakeBookingRepository(bookings: bookings),
      );
      await _pumpScreen(tester, const MyBookingsScreen(), services: services);
    }

    // The card or tab labelled [label]; the second pump lets the new list fade in.
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await _settle(tester);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> showHistory(WidgetTester tester) => choose(tester, 'History');

    testWidgets('an accepted move-in under way is still current, and can be cancelled but not moved', (tester) async {
      await open(tester, [
        request('Running stay', offset: -40, status: BookingStatus.accepted, kind: BookingKind.booking),
      ]);

      expect(find.text('Running stay'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Reschedule'), findsNothing);

      await showHistory(tester);
      expect(find.text('Running stay'), findsNothing);
    });

    testWidgets('a request still ahead can be rescheduled', (tester) async {
      await open(tester, [request('Coming visit', offset: 3)]);
      await choose(tester, 'Visit requests');

      expect(find.text('Reschedule'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Expired'), findsNothing);
    });

    testWidgets('an unanswered request whose date passed is history, labelled Expired', (tester) async {
      await open(tester, [request('Missed visit', offset: -2)]);
      await choose(tester, 'Visit requests');

      expect(find.text('Missed visit'), findsNothing);
      await showHistory(tester);
      expect(find.text('Missed visit'), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Pending'), findsNothing);
      expect(find.text('Reschedule'), findsNothing);
    });
  });

  group('reviews screen', () {
    testWidgets('with no reviews it shows no fabricated distribution or category averages', (tester) async {
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: FakeReviewRepository(),
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services);

      expect(find.text('4.7'), findsNothing);
      expect(find.text('4.8'), findsNothing);
      expect(find.textContaining('Security'), findsNothing);
      expect(find.text('Write a Review'), findsOneWidget);

      // Every bar is empty.
      final bars = tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(bars, hasLength(5));
      for (final bar in bars) {
        expect(bar.value, 0);
      }
    });

    testWidgets('a student who already reviewed the listing cannot review it again', (tester) async {
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: FakeReviewRepository(reviews: [sampleReview(userId: studentProfile.id)]),
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services);

      expect(find.text('You reviewed this property'), findsOneWidget);
      final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
      expect(button.onPressed, isNull);
      expect(find.text('You can review after an accepted visit or stay'), findsNothing);
    });

    Future<FakeReviewRepository> open(WidgetTester tester, FakeReviewRepository reviews, {Locale? locale}) async {
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: reviews,
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services, locale: locale);
      await _settle(tester);
      return reviews;
    }

    VoidCallback? writeAction(WidgetTester tester) =>
        tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed;

    testWidgets('without an accepted visit or stay writing is off, and the reason is shown', (tester) async {
      final reviews = await open(tester, FakeReviewRepository(eligible: false));

      expect(find.text('Write a Review'), findsOneWidget);
      expect(writeAction(tester), isNull);
      expect(find.text('You can review after an accepted visit or stay'), findsOneWidget);
      expect(reviews.asked, [('listing-1', studentProfile.id)]);
    });

    testWidgets('the reason is shown in Arabic', (tester) async {
      await open(tester, FakeReviewRepository(eligible: false), locale: const Locale('ar'));

      expect(find.text('يمكنك التقييم بعد زيارة أو إقامة مقبولة'), findsOneWidget);
      expect(writeAction(tester), isNull);
    });

    testWidgets('with a stay that has begun writing is open', (tester) async {
      await open(tester, FakeReviewRepository());

      expect(writeAction(tester), isNotNull);
      expect(find.text('You can review after an accepted visit or stay'), findsNothing);
    });

    testWidgets('when the stay cannot be checked, writing stays open for the rules to decide', (tester) async {
      await open(tester, FakeReviewRepository(failEligibility: true));

      expect(writeAction(tester), isNotNull);
      expect(find.text('You can review after an accepted visit or stay'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('reporting a review', () {
    Future<FakeReportRepository> open(WidgetTester tester, List<Review> reviews, {Locale? locale}) async {
      final reports = FakeReportRepository();
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: FakeReviewRepository(reviews: reviews),
        reports: reports,
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services, locale: locale);
      await _settle(tester);
      return reports;
    }

    Future<void> report(WidgetTester tester, String reason) async {
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(find.text('Report review'), findsOneWidget);
      await tester.tap(find.text(reason));
      await _settle(tester);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }

    testWidgets('asks why, files the stored review, and says when it was already reported', (tester) async {
      tallSurface(tester);
      final review = sampleReview(userId: 'other-1');
      final reports = await open(tester, [review]);

      await report(tester, 'False or misleading review');

      final filed = reports.reviewReports.single;
      expect(filed.id, '${review.id}__${studentProfile.id}');
      expect(
        (filed.reviewId, filed.propertyId, filed.authorId, filed.reporterId),
        (review.id, review.propertyId, 'other-1', studentProfile.id),
      );
      expect((filed.text, filed.reason, filed.status), (review.comment, 'False or misleading review', 'open'));
      expect(find.text('Review reported. Thank you for keeping UniStay safe.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));

      await report(tester, 'Spam or scam');

      expect(reports.reviewReports, hasLength(1));
      expect(find.text('This review was already reported, or it cannot be reported now.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets("one's own review has no Report action", (tester) async {
      tallSurface(tester);
      await open(tester, [sampleReview(userId: studentProfile.id)]);

      expect(find.byType(ReviewCard), findsOneWidget);
      expect(find.text('Report'), findsNothing);
    });

    testWidgets('only the other reviews offer it', (tester) async {
      tallSurface(tester);
      await open(tester, [sampleReview(userId: studentProfile.id), sampleReview(userId: 'other-1')]);

      expect(find.byType(ReviewCard), findsNWidgets(2));
      expect(find.text('Report'), findsOneWidget);
    });

    testWidgets('closing the reasons files nothing', (tester) async {
      tallSurface(tester);
      final reports = await open(tester, [sampleReview(userId: 'other-1')]);

      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.text('Report review'), findsNothing);
      expect(reports.reviewReports, isEmpty);
    });

    testWidgets('the action and its reasons are in Arabic, and fit 360px', (tester) async {
      tester.view.physicalSize = const Size(360, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, [sampleReview(userId: 'other-1')], locale: const Locale('ar'));
      final ar = lookupAppLocalizations(const Locale('ar'));

      await tester.tap(find.text(ar.reviewReport));
      await tester.pumpAndSettle();

      expect(find.text(ar.reviewReportTitle), findsOneWidget);
      for (final reason in Catalog.reviewReportReasons) {
        final label = reportReasonLabel(ar, reason);
        expect(label, isNot(reason));
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('narrow screens (360px)', () {
    /// A 360-pixel-wide phone (the common small Android width).
    void phoneWidth(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
    }

    Future<void> expectSlotsInside360(WidgetTester tester) async {
      final pills = find.byType(ChoicePill);
      expect(pills, findsWidgets);
      for (var i = 0; i < tester.widgetList(pills).length; i++) {
        final rect = tester.getRect(pills.at(i));
        expect(rect.left, greaterThanOrEqualTo(0), reason: 'pill $i starts off screen');
        expect(rect.right, lessThanOrEqualTo(360), reason: 'pill $i is cut off at the edge');
      }
      expect(tester.takeException(), isNull, reason: 'a layout overflow was reported');
    }

    testWidgets('the visit time buttons fit a 360px screen', (tester) async {
      phoneWidth(tester);
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
      );
      await _pumpScreen(tester, const BookingScreen(propertyId: 'listing-1'), services: services);

      await expectSlotsInside360(tester);
    });

    testWidgets('the visit time buttons fit a 360px screen in Arabic', (tester) async {
      phoneWidth(tester);
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
      );
      await _pumpScreen(
        tester,
        const BookingScreen(propertyId: 'listing-1'),
        services: services,
        locale: const Locale('ar'),
      );

      await expectSlotsInside360(tester);
    });

    testWidgets('a long reviewer name stays readable beside the Verified Student badge', (tester) async {
      phoneWidth(tester);
      const name = 'Mohamed Abdel-Rahman El-Sayed Ibrahim';
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: FakeReviewRepository(reviews: [
          sampleReview(userId: 'other-1', verifiedStudent: true, userName: name),
        ]),
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services);

      final nameText = find.text(name);
      expect(nameText, findsOneWidget);
      expect(find.text('Verified Student'), findsOneWidget);
      expect(tester.getRect(nameText).right, lessThanOrEqualTo(360));
      expect(tester.getSize(nameText).width, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a review by a deleted student reads as Deleted user', (tester) async {
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: FakeReviewRepository(reviews: [sampleReview(userId: 'other-1', userName: '')]),
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services);

      expect(find.text('Deleted user'), findsOneWidget);
    });
  });

  group('review badges', () {
    testWidgets('a review by a verified university student shows the Verified Student pill', (tester) async {
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
        reviews: FakeReviewRepository(reviews: [
          sampleReview(userId: 'other-1', verifiedStudent: true),
          sampleReview(userId: 'other-2'),
        ]),
      );
      await _pumpScreen(tester, const ReviewsScreen(propertyId: 'listing-1'), services: services);

      expect(find.text('Verified Student'), findsOneWidget);
    });
  });

  group('filters screen', () {
    testWidgets('default bounds read as Any price and Any distance', (tester) async {
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
      );
      await _pumpScreen(tester, const FiltersScreen(), services: services);

      expect(find.text('Any price'), findsOneWidget);
      expect(find.text('Any distance'), findsOneWidget);
    });

    testWidgets('a capped rent shows the amount instead of Any price', (tester) async {
      final search = SearchCubit()..setFilters(FilterState.defaults.copyWith(maxRent: 8000));
      final services = buildServices(
        auth: FakeAuthRepository(),
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [sampleListing()]),
      );
      addTearDown(search.close);
      await _pumpScreen(tester, const FiltersScreen(), services: services, search: search);

      expect(find.text('Up to EGP 8,000'), findsOneWidget);
      expect(find.text('Any price'), findsNothing);
    });
  });

  group('CompareCubit', () {
    test('accepts up to three properties and reports the refused fourth', () {
      final cubit = CompareCubit();
      addTearDown(cubit.close);

      expect(cubit.toggle('a'), isTrue);
      expect(cubit.toggle('b'), isTrue);
      expect(cubit.toggle('c'), isTrue);
      expect(cubit.toggle('d'), isFalse);
      expect(cubit.state, ['a', 'b', 'c']);
    });

    test('removing a selected property is always accepted, freeing a slot', () {
      final cubit = CompareCubit();
      addTearDown(cubit.close);
      cubit.toggle('a');
      cubit.toggle('b');
      cubit.toggle('c');

      expect(cubit.toggle('a'), isTrue);
      expect(cubit.toggle('d'), isTrue);
      expect(cubit.state, ['b', 'c', 'd']);
    });
  });
}
