// The landlord's property cards (views, requests, the overflow menu), the dashboard totals that
// count up, and listings that cannot be read.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/screens/property_form_screen.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

final _l = lookupAppLocalizations(const Locale('en'));

const _landlord = UserProfile(id: 'landlord-1', name: 'Omar Hassan', email: 'o@example.com', role: UserRole.landlord);

Property _listing(String id, int views) => Property.fromMap(id, {
      'title': 'Flat $id',
      'landlordId': 'landlord-1',
      'university': '6th of October University',
      'monthlyRent': 3500,
      'views': views,
      'favoritesCount': 3,
    });

Booking _request(String id, String propertyId) => Booking(
      id: id,
      propertyId: propertyId,
      propertyTitle: 'Flat',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: 's1',
      studentName: 'Sara',
      studentPhone: '',
      landlordId: 'landlord-1',
      kind: BookingKind.visit,
      date: '2099-12-01',
      timeSlot: '10:00 AM',
      roomOption: '',
      notes: '',
      status: BookingStatus.pending,
      createdAt: 1,
    );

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
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_landlord);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fails the first reads, as many as [failures].
class _Properties implements PropertyRepository {
  _Properties({this.failures = 0});

  int failures;

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) {
    if (failures > 0) {
      failures--;
      return Stream.error(StateError('unavailable'));
    }
    return Stream.value([_listing('p1', 1250), _listing('p2', 7)]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Three requests for the first listing, one of them in both lists. With [more] the live page is
/// full, so there may be older requests.
class _Bookings implements BookingRepository {
  _Bookings({this.more = false});

  final bool more;

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value([
        _request('b1', 'p1'),
        _request('b2', 'p1'),
        if (more) for (var i = 0; i < limit - 2; i++) _request('other-$i', 'p9'),
      ]);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) =>
      Stream.value([_request('b2', 'p1'), _request('b3', 'p1')]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Unused implements ReviewRepository, ReportRepository, AdminRepository, DeviceRepository, PushGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  _Properties? properties,
  _Bookings? bookings,
  bool still = false,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final unused = _Unused();
  final services = UniStayServices(
    auth: _Auth(),
    users: _Users(),
    properties: properties ?? _Properties(),
    reviews: unused,
    bookings: bookings ?? _Bookings(),
    chat: _Chat(),
    notifications: _Notifications(),
    reports: unused,
    admin: unused,
    devices: unused,
    push: unused,
  );
  final session = SessionCubit(auth: services.auth, users: services.users, requiredRole: UserRole.landlord);
  addTearDown(session.close);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => LandlordPropertiesCubit(session: session, properties: services.properties)),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => LandlordPendingCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider<LandlordAgendaCubit>(create: (_) => LandlordAgendaCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: services.notifications)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: child!,
          ),
          home: screen,
        ),
      ),
    ),
  );
  if (settle) {
    await _frames(tester);
  } else {
    await tester.pump();
    await tester.pump();
  }
}

Finder _card(String id) => find.byKey(ValueKey('listing-$id'));

Finder _in(String id, String text) => find.descendant(of: _card(id), matching: find.text(text));

void main() {
  testWidgets('a property card shows its views and requests, and keeps Delete in a menu', (tester) async {
    await _pump(tester, const MyPropertiesScreen());

    expect(_in('p1', _l.landlordCardViews('1,250')), findsOneWidget);
    expect(_in('p1', _l.landlordCardRequests('3')), findsOneWidget);
    expect(_in('p2', _l.landlordCardViews('7')), findsOneWidget);
    expect(_in('p2', _l.landlordCardRequests('0')), findsOneWidget);

    expect(find.text(_l.commonDelete), findsNothing);
    await tester.tap(find.byTooltip(_l.landlordMoreActions('Flat p1')));
    await tester.pumpAndSettle();
    expect(find.text(_l.commonDelete), findsOneWidget);
  });

  testWidgets('a count of requests that may not be whole says so', (tester) async {
    await _pump(tester, const MyPropertiesScreen(), bookings: _Bookings(more: true));

    expect(_in('p1', _l.landlordCardRequests('3+')), findsOneWidget);
  });

  for (final still in [false, true]) {
    testWidgets(still ? 'dashboard totals show at once with reduced motion' : 'dashboard totals count up',
        (tester) async {
      await _pump(tester, const DashboardScreen(), still: still, settle: false);
      if (still) await tester.pump();

      expect(find.text('1,257'), still ? findsOneWidget : findsNothing);
      await _frames(tester);
      expect(find.text('1,257'), findsOneWidget);
    });
  }

  testWidgets('listings that cannot be read are not shown as none', (tester) async {
    await _pump(tester, const MyPropertiesScreen(), properties: _Properties(failures: 1));

    expect(find.text(_l.landlordPropertiesLoadFailed), findsOneWidget);
    expect(find.text(_l.landlordNoPropertiesTitle), findsNothing);
    expect(find.text(_l.landlordMyPropertiesTitle('0')), findsNothing);

    await tester.tap(find.text(_l.commonRetry));
    await _frames(tester);
    expect(find.byType(ErrorState), findsNothing);
    expect(_card('p1'), findsOneWidget);
  });

  testWidgets('the dashboard of listings that cannot be read shows no zero totals', (tester) async {
    await _pump(tester, const DashboardScreen(), properties: _Properties(failures: 1));

    expect(find.text(_l.landlordPropertiesLoadFailed), findsOneWidget);
    expect(find.text(_l.landlordNoListingsHint), findsNothing);
    // Listings, occupied listings and views have no total (the chart of requests below is not about listings).
    expect(find.text('–'), findsNWidgets(3));
  });

  testWidgets('editing a listing that cannot be read does not call it gone', (tester) async {
    await _pump(tester, const PropertyFormRoute(propertyId: 'p1'), properties: _Properties(failures: 1));

    expect(find.text(_l.landlordPropertiesLoadFailed), findsOneWidget);
    expect(find.text(_l.landlordListingGone), findsNothing);
  });
}
