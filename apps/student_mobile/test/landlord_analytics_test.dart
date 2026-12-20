// The landlord side of the combined app reaches the analytics pages, from the dashboard and from a
// link opened before signing in.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/router.dart';
import 'package:landlord_mobile/screens/analytics_screens.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

const _landlord = UserProfile(id: 'landlord-1', name: 'Omar', email: 'omar@x.test', role: UserRole.landlord);

class _Properties extends FakePropertyRepository {
  _Properties() : super(listings: [sampleListing()]);

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(listings);

  @override
  Future<List<Property>> allByLandlord(String landlordId) async => listings;
}

class _Bookings extends FakeBookingRepository {
  _Bookings() : super(bookings: [sampleVisit()]);

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value(bookings);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => Stream.value(bookings);

  @override
  Future<List<Booking>> allForLandlord(String landlordId, {String? propertyId}) async => bookings;
}

class _Reviews extends FakeReviewRepository {
  @override
  Future<List<Review>> allForProperties(List<String> propertyIds) async => const [];
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The combined app, with nobody signed in yet. [router] gives the router in use.
Future<({FakeAuthRepository auth, GoRouter Function() router})> _app(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the app's, so the text is scaled down to fit the dashboard.
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final auth = FakeAuthRepository();
  late GoRouter router;
  await tester.pumpWidget(UniStayAppRoot.multiRole(
    services: buildServices(
      auth: auth,
      users: FakeUserRepository(profile: _landlord),
      properties: _Properties(),
      bookings: _Bookings(),
      reviews: _Reviews(),
      notifications: _Notifications(),
    ),
    title: 'UniStay',
    roleRouters: {
      UserRole.student: (session) => router = buildStudentRouter(session, combined: true),
      UserRole.landlord: (session) => router = buildLandlordRouter(session, combined: true),
    },
    extraProviders: (session, s) => [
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
  return (auth: auth, router: () => router);
}

void main() {
  testWidgets("a landlord opens the analytics from the dashboard's card and rows", (tester) async {
    final app = await _app(tester);
    app.auth.emitUid(_landlord.id);
    await _frames(tester);

    await tester.tap(find.text(_l.analyticsViewAll));
    await _frames(tester);
    expect(find.text(_l.analyticsAllProperties), findsOneWidget);

    app.router().pop();
    await _frames(tester);
    await tester.tap(find.byTooltip(_l.analyticsOpen));
    await _frames(tester);

    expect(tester.widget<AnalyticsScreen>(find.byType(AnalyticsScreen)).propertyId, 'listing-1');
    expect(find.text(_l.analyticsFunnelTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final path in [LandlordRoutes.analytics, LandlordRoutes.analyticsOf('listing-1')]) {
    testWidgets('a link to $path opened signed out is shown once the landlord signs in', (tester) async {
      final app = await _app(tester);
      app.auth.emitUid(null);
      await _frames(tester);
      app.router().go(path);
      await _frames(tester);
      expect(find.byType(AnalyticsScreen), findsNothing);

      app.auth.emitUid(_landlord.id);
      await _frames(tester);

      expect(find.byType(AnalyticsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
