// A listing hidden from students: its owner sees it marked, with the reason, on their listing cards
// and the listing's pages, and can still edit it, change its availability and its photos.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/screens/analytics_screens.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/screens/property_form_screen.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

final _en = lookupAppLocalizations(const Locale('en'));

/// A 1x1 transparent PNG, so map tiles load from memory instead of the network.
final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

class _MemoryTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(_png);
}

const _landlord = UserProfile(
  id: 'landlord-1',
  name: 'Omar Hassan',
  email: 'omar@example.com',
  role: UserRole.landlord,
  phone: '0100000001',
);

Property _listing(String id, String title, {bool hidden = false}) => Property(
      id: id,
      title: title,
      address: '12 Tahrir St, Giza',
      area: '12 Tahrir St',
      university: '6th of October University',
      distanceKm: 1,
      monthlyRent: 3500,
      deposit: 3500,
      additionalCosts: '',
      type: PropertyType.privateRoom,
      gender: GenderPref.any,
      furnished: true,
      rooms: 2,
      availableBeds: 1,
      availability: AvailabilityStatus.available,
      featured: false,
      rating: 0,
      reviewCount: 0,
      views: 5,
      favoritesCount: 1,
      description: 'Quiet flat.',
      rules: const [],
      amenities: const [],
      photos: const [],
      lat: 29.977,
      lng: 30.948,
      landlordId: 'landlord-1',
      landlordName: 'Omar Hassan',
      landlordPhone: '0100000001',
      nearbyServices: const [],
      createdAt: 0,
      hidden: hidden,
    );

final _hidden = _listing('p1', 'Hidden Flat', hidden: true);
final _shown = _listing('p2', 'Shown Flat');

class _Auth implements AuthRepository {
  @override
  Stream<String?> authStateChanges() => Stream.value('landlord-1');

  @override
  String? get currentUserId => 'landlord-1';

  @override
  bool get isEmailVerified => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserRepository {
  _Users({required this.suspended});

  final bool suspended;

  /// The accounts whose suspension was asked for.
  final asked = <String>[];

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_landlord);

  @override
  Stream<Suspension?> watchSuspension(String uid) {
    asked.add(uid);
    return Stream.value(
        suspended ? const Suspension(userId: 'landlord-1', reason: 'x', adminId: 'a', createdAt: 1) : null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Verifications implements VerificationRepository {
  _Verifications(this.status);

  final VerificationStatus status;

  @override
  Stream<Verification?> watch(String userId) => Stream.value(status == VerificationStatus.none
      ? null
      : Verification(userId: userId, role: UserRole.landlord, status: status, fullName: 'Omar Hassan'));

  @override
  Stream<bool> watchEnforced() => Stream.value(false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Properties implements PropertyRepository {
  _Properties(this.listings);

  final List<Property> listings;
  final saved = <Property>[];
  final availability = <(String, AvailabilityStatus)>[];

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(listings);

  @override
  Future<List<Property>> allByLandlord(String landlordId) async => listings;

  @override
  Future<List<DailyStats>> dailyStats(String propertyId,
          {required String landlordId, required String fromDay}) async =>
      const [];

  @override
  Future<String> save(Property property, {bool keepBeds = false}) async {
    saved.add(property);
    return property.id;
  }

  @override
  Future<void> setAvailability(String propertyId, AvailabilityStatus status,
      {int? availableBeds, String? Function()? availableFrom}) async =>
      availability.add((propertyId, status));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bookings implements BookingRepository {
  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value(const []);

  @override
  Future<List<Booking>> allForLandlord(String landlordId, {String? propertyId}) async => const [];

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reviews implements ReviewRepository {
  @override
  Future<List<Review>> allForProperties(List<String> propertyIds) async => const [];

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

class _Unused implements ReportRepository, AdminRepository, DeviceRepository, PushGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<({_Properties properties, _Users users})> _pump(
  WidgetTester tester,
  Widget screen, {
  bool suspended = false,
  VerificationStatus status = VerificationStatus.approved,
  List<Property>? listings,
  Size size = const Size(800, 4000),
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final users = _Users(suspended: suspended);
  final properties = _Properties(listings ?? [_hidden, _shown]);
  final unused = _Unused();
  final services = UniStayServices(
    auth: _Auth(),
    users: users,
    properties: properties,
    reviews: _Reviews(),
    bookings: _Bookings(),
    chat: _Chat(),
    notifications: _Notifications(),
    reports: unused,
    admin: unused,
    devices: unused,
    push: unused,
    verifications: _Verifications(status),
  );
  final session = SessionCubit(auth: services.auth, users: users, requiredRole: UserRole.landlord);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => screen),
      GoRoute(path: LandlordRoutes.properties, builder: (_, __) => const Text('properties')),
    ],
  );
  addTearDown(session.close);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => VerificationCubit(session: session, verifications: services.verifications)),
          BlocProvider(create: (_) => LandlordPropertiesCubit(session: session, properties: properties)),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => LandlordPendingCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider<LandlordAgendaCubit>(create: (_) => LandlordAgendaCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: services.notifications)),
        ],
        child: MaterialApp.router(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _frames(tester);
  return (properties: properties, users: users);
}

void main() {
  group('the owner is told why a listing is hidden', () {
    final cases = <String, (bool, VerificationStatus, List<String>)>{
      'a suspension': (true, VerificationStatus.approved, [_en.listingHiddenSuspended]),
      'a withdrawn approval': (false, VerificationStatus.revoked, [_en.listingHiddenRevoked]),
      'both': (true, VerificationStatus.revoked, [_en.listingHiddenSuspended, _en.listingHiddenRevoked]),
      'an expired approval': (false, VerificationStatus.expired, [_en.listingHiddenExpired]),
      'a suspension and an expired approval': (
        true,
        VerificationStatus.expired,
        [_en.listingHiddenSuspended, _en.listingHiddenExpired]
      ),
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      testWidgets('on the cards of My Properties: $key', (tester) async {
        final (suspended, status, reasons) = value;
        final app = await _pump(tester, const MyPropertiesScreen(), suspended: suspended, status: status);

        // On the hidden listing's card only.
        expect(find.text(_en.listingHiddenFromStudents), findsOneWidget);
        for (final reason in [_en.listingHiddenSuspended, _en.listingHiddenRevoked, _en.listingHiddenExpired]) {
          expect(find.text(reason), reasons.contains(reason) ? findsOneWidget : findsNothing);
        }
        expect(app.users.asked, ['landlord-1']);
      });
    }

    testWidgets('a listing that is not hidden has no mark, and nothing is read for one', (tester) async {
      final app = await _pump(tester, const MyPropertiesScreen(),
          listings: [_shown], status: VerificationStatus.revoked);

      expect(find.text(_en.listingHiddenFromStudents), findsNothing);
      expect(find.text(_en.listingHiddenRevoked), findsNothing);
      expect(app.users.asked, isEmpty);
    });

    testWidgets('on the dashboard', (tester) async {
      await _pump(tester, const DashboardScreen(), status: VerificationStatus.revoked);

      expect(find.text(_en.listingHiddenFromStudents), findsOneWidget);
      expect(find.text(_en.listingHiddenRevoked), findsOneWidget);
    });

    testWidgets('on the analytics of every listing', (tester) async {
      await _pump(tester, const AnalyticsScreen(), suspended: true);

      expect(find.text(_en.listingHiddenFromStudents), findsOneWidget);
      expect(find.text(_en.listingHiddenSuspended), findsOneWidget);
    });

    testWidgets('on the page of one listing, and not on another’s', (tester) async {
      await _pump(tester, const AnalyticsScreen(propertyId: 'p1'), suspended: true);

      expect(find.text(_en.listingHiddenFromStudents), findsOneWidget);
      expect(find.text(_en.listingHiddenSuspended), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, const AnalyticsScreen(propertyId: 'p2'), suspended: true);
      expect(find.text(_en.listingHiddenFromStudents), findsNothing);
    });

    testWidgets('in Arabic, on a narrow phone', (tester) async {
      final ar = lookupAppLocalizations(const Locale('ar'));
      await _pump(tester, const MyPropertiesScreen(),
          suspended: true,
          status: VerificationStatus.revoked,
          size: const Size(360, 1600),
          locale: const Locale('ar'));

      expect(find.text(ar.listingHiddenFromStudents), findsOneWidget);
      expect(find.text(ar.listingHiddenRevoked), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the owner keeps working on a hidden listing', () {
    testWidgets('its availability changes', (tester) async {
      final app = await _pump(tester, const MyPropertiesScreen(), listings: [_hidden], suspended: true);

      await tester.tap(find.text(_en.landlordMarkFull));
      await _frames(tester);

      expect(app.properties.availability, [('p1', AvailabilityStatus.fullyBooked)]);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('its details are edited, and the save leaves the mark and the photos alone', (tester) async {
      final app = await _pump(
          tester, PropertyFormScreen(editing: _hidden, tileProvider: _MemoryTiles()),
          status: VerificationStatus.revoked, size: const Size(900, 3200));
      expect(find.text(_en.listingHiddenFromStudents), findsOneWidget);
      expect(find.text(_en.listingHiddenRevoked), findsOneWidget);

      await tester.enterText(
          find.descendant(of: find.byKey(const Key('title')), matching: find.byType(TextFormField)), 'Repainted Flat');
      await tester.ensureVisible(find.byType(PrimaryButton));
      await tester.tap(find.byType(PrimaryButton));
      await _frames(tester);

      final saved = app.properties.saved.single;
      expect(saved.title, 'Repainted Flat');
      expect(saved.photos, _hidden.photos);
      expect(saved.toEditableMap().containsKey('hidden'), isFalse);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
