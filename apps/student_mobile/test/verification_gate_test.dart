// The booking screen while verification is enforced: the banner, the message, and nothing sent.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:student_mobile/router.dart';
import 'package:student_mobile/screens/booking_screens.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

class _Verifications implements VerificationRepository {
  _Verifications(this.record);

  final Verification? record;

  @override
  Stream<Verification?> watch(String userId) => Stream.value(record);

  @override
  Stream<bool> watchEnforced() => Stream.value(true);

  @override
  Future<Verification?> find(String userId) async => record;

  @override
  Future<bool> isEnforced() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<FakeBookingRepository> _pumpBooking(WidgetTester tester, _Verifications verifications) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final bookings = FakeBookingRepository();
  final services = buildServices(
    users: FakeUserRepository(profile: studentProfile),
    properties: FakePropertyRepository(listings: [sampleListing()]),
    bookings: bookings,
    verifications: verifications,
  );
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final router = GoRouter(
    initialLocation: StudentRoutes.booking('listing-1'),
    routes: [
      GoRoute(path: '/property/:id/book', builder: (_, __) => const BookingScreen(propertyId: 'listing-1')),
      GoRoute(path: StudentRoutes.myBookings, builder: (_, __) => const Text('my bookings')),
    ],
  );
  addTearDown(() async {
    router.dispose();
    await session.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => VerificationCubit(session: session, verifications: verifications)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _settle(tester);
  return bookings;
}

void main() {
  testWidgets('an unapproved student sees why, and a request is not sent', (tester) async {
    final bookings = await _pumpBooking(tester, _Verifications(null));

    expect(find.text(_l.verificationBannerStudent), findsOneWidget);
    await tester.tap(find.text(_l.bookingConfirmVisit));
    await _settle(tester);

    expect(find.text(_l.failureVerificationRequired), findsOneWidget);
    expect(bookings.created, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('an approved student sends it, without a banner', (tester) async {
    final bookings = await _pumpBooking(
      tester,
      _Verifications(const Verification(
          userId: 'student-1', role: UserRole.student, status: VerificationStatus.approved)),
    );

    expect(find.text(_l.verificationBannerStudent), findsNothing);
    await tester.tap(find.text(_l.bookingConfirmVisit));
    await _settle(tester);

    expect(bookings.created, hasLength(1));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('both apps open the Verification screen from its path', (tester) async {
    final session = SessionCubit(auth: FakeAuthRepository(), users: FakeUserRepository());
    final router = buildStudentRouter(session);
    addTearDown(() async {
      router.dispose();
      await session.close();
    });

    expect(
      router.configuration.findMatch(Uri.parse(SharedRoutes.verification)).matches,
      isNotEmpty,
    );
  });
}
